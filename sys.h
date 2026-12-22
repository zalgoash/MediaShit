#ifndef MEDIASHIT_SYS_H
#define MEDIASHIT_SYS_H

#include <errno.h>
#include <fcntl.h>
#include <poll.h>
#include <signal.h>
#include <stdlib.h>
#include <string.h>
#include <sys/ioctl.h>
#include <termios.h>
#include <unistd.h>

enum {
	MS_KEY_NONE      = 0,
	MS_KEY_ENTER     = 1001,
	MS_KEY_ESC       = 1002,
	MS_KEY_TAB       = 1003,
	MS_KEY_BACKSPACE = 1004,
	MS_KEY_UP        = 1005,
	MS_KEY_DOWN      = 1006,
	MS_KEY_RIGHT     = 1007,
	MS_KEY_LEFT      = 1008,
	MS_KEY_CTRL_C    = 1009
};

static struct termios ms_orig_tio;
static volatile sig_atomic_t ms_term_active = 0;

static void ms_write_all_fd(int fd, const char *buf, size_t len) {
	size_t off = 0;
	while (off < len) {
		ssize_t n = write(fd, buf + off, len - off);
		if (n > 0) {
			off += (size_t)n;
		} else if (n < 0 && errno == EINTR) {
			continue;
		} else {
			break;
		}
	}
}

static void ms_term_exit_raw(void) {
	if (!ms_term_active) {
		return;
	}
	ms_term_active = 0;
	tcsetattr(STDIN_FILENO, TCSAFLUSH, &ms_orig_tio);
	const char *seq = "\x1b[0m\x1b[?25h\x1b[?1049l";
	ms_write_all_fd(STDOUT_FILENO, seq, strlen(seq));
}

static void ms_sig_handler(int sig) {
	ms_term_exit_raw();
	_exit(128 + sig);
}

static inline int ms_term_enter_raw(void) {
	if (!isatty(STDIN_FILENO) || !isatty(STDOUT_FILENO)) {
		return -1;
	}
	if (tcgetattr(STDIN_FILENO, &ms_orig_tio) != 0) {
		return -1;
	}
	struct termios raw = ms_orig_tio;
	raw.c_iflag &= ~(unsigned int)(IGNBRK | BRKINT | PARMRK | ISTRIP | INLCR | IGNCR | ICRNL | IXON);
	raw.c_oflag &= ~(unsigned int)(OPOST);
	raw.c_lflag &= ~(unsigned int)(ECHO | ECHONL | ICANON | ISIG | IEXTEN);
	raw.c_cflag &= ~(unsigned int)(CSIZE | PARENB);
	raw.c_cflag |= (unsigned int)(CS8);
	raw.c_cc[VMIN] = 1;
	raw.c_cc[VTIME] = 0;

	if (tcsetattr(STDIN_FILENO, TCSAFLUSH, &raw) != 0) {
		return -1;
	}
	ms_term_active = 1;
	atexit(ms_term_exit_raw);
	signal(SIGTERM, ms_sig_handler);
	signal(SIGHUP, ms_sig_handler);

	const char *seq = "\x1b[?1049h\x1b[?25l\x1b[2J\x1b[H";
	ms_write_all_fd(STDOUT_FILENO, seq, strlen(seq));
	return 0;
}

static inline void ms_stdout_write(const unsigned char *buf, int len) {
	if (len > 0) {
		ms_write_all_fd(STDOUT_FILENO, (const char *)buf, (size_t)len);
	}
}

static inline int ms_term_size(int *cols, int *rows) {
	struct winsize ws;
	memset(&ws, 0, sizeof(ws));
	if (ioctl(STDOUT_FILENO, TIOCGWINSZ, &ws) == 0 && ws.ws_col > 0 && ws.ws_row > 0) {
		*cols = (int)ws.ws_col;
		*rows = (int)ws.ws_row;
		return 0;
	}
	*cols = 80;
	*rows = 24;
	return -1;
}

static int ms_poll_read_byte(int fd, int timeout_ms, unsigned char *out) {
	struct pollfd pfd;
	pfd.fd = fd;
	pfd.events = POLLIN;
	pfd.revents = 0;
	int r;
	do {
		r = poll(&pfd, 1, timeout_ms);
	} while (r < 0 && errno == EINTR);
	if (r <= 0) {
		return 0;
	}
	if (pfd.revents & (POLLIN | POLLHUP)) {
		ssize_t n = read(fd, out, 1);
		if (n == 1) {
			return 1;
		}
		if (n == 0) {
			return -1;
		}
		if (errno == EAGAIN || errno == EWOULDBLOCK) {
			return 0;
		}
		return -1;
	}
	return -1;
}

static inline int ms_stdin_read_key(int timeout_ms) {
	unsigned char c = 0;
	if (ms_poll_read_byte(STDIN_FILENO, timeout_ms, &c) != 1) {
		return MS_KEY_NONE;
	}
	if (c == 3) {
		return MS_KEY_CTRL_C;
	}
	if (c == '\r' || c == '\n') {
		return MS_KEY_ENTER;
	}
	if (c == '\t') {
		return MS_KEY_TAB;
	}
	if (c == 127 || c == 8) {
		return MS_KEY_BACKSPACE;
	}
	if (c == 0x1b) {
		unsigned char seq[2] = {0, 0};
		if (ms_poll_read_byte(STDIN_FILENO, 25, &seq[0]) != 1) {
			return MS_KEY_ESC;
		}
		if (seq[0] == '[' || seq[0] == 'O') {
			if (ms_poll_read_byte(STDIN_FILENO, 25, &seq[1]) == 1) {
				switch (seq[1]) {
					case 'A': return MS_KEY_UP;
					case 'B': return MS_KEY_DOWN;
					case 'C': return MS_KEY_RIGHT;
					case 'D': return MS_KEY_LEFT;
					default: break;
				}
			}
		}
		return MS_KEY_ESC;
	}
	return (int)c;
}

static inline int ms_atci_open(const unsigned char *path) {
	int fd = open((const char *)path, O_RDWR | O_NOCTTY | O_NONBLOCK);
	if (fd < 0) {
		return -1;
	}
	struct termios tio;
	if (tcgetattr(fd, &tio) == 0) {
		tio.c_iflag &= ~(unsigned int)(IGNBRK | BRKINT | PARMRK | ISTRIP | INLCR | IGNCR | ICRNL | IXON);
		tio.c_oflag &= ~(unsigned int)(OPOST);
		tio.c_lflag &= ~(unsigned int)(ECHO | ECHONL | ICANON | ISIG | IEXTEN);
		tio.c_cflag &= ~(unsigned int)(CSIZE | PARENB);
		tio.c_cflag |= (unsigned int)(CS8 | CREAD | CLOCAL);
		tio.c_cc[VMIN] = 0;
		tio.c_cc[VTIME] = 0;
		tcsetattr(fd, TCSANOW, &tio);
	}
	tcflush(fd, TCIOFLUSH);
	return fd;
}

static inline void ms_atci_flush(int fd) {
	if (fd < 0) {
		return;
	}
	tcflush(fd, TCIOFLUSH);
	unsigned char trash[4096];
	while (read(fd, trash, sizeof(trash)) > 0) {
	}
}

static inline int ms_atci_write(int fd, const unsigned char *buf, int len) {
	if (fd < 0 || len <= 0) {
		return -1;
	}
	int off = 0;
	while (off < len) {
		ssize_t n = write(fd, buf + off, (size_t)(len - off));
		if (n > 0) {
			off += (int)n;
		} else if (n < 0 && (errno == EINTR || errno == EAGAIN || errno == EWOULDBLOCK)) {
			struct pollfd pfd;
			pfd.fd = fd;
			pfd.events = POLLOUT;
			pfd.revents = 0;
			poll(&pfd, 1, 200);
		} else {
			return -1;
		}
	}
	return off;
}

static inline int ms_atci_read(int fd, int timeout_ms, unsigned char *buf, int cap) {
	if (fd < 0 || cap <= 0) {
		return -1;
	}
	struct pollfd pfd;
	pfd.fd = fd;
	pfd.events = POLLIN;
	pfd.revents = 0;
	int r;
	do {
		r = poll(&pfd, 1, timeout_ms);
	} while (r < 0 && errno == EINTR);
	if (r <= 0) {
		return 0;
	}
	if (pfd.revents & (POLLIN | POLLHUP)) {
		ssize_t n = read(fd, buf, (size_t)cap);
		if (n > 0) {
			return (int)n;
		}
		if (n == 0) {
			return -1;
		}
		if (errno == EAGAIN || errno == EWOULDBLOCK) {
			return 0;
		}
		return -1;
	}
	return -1;
}

static inline void ms_atci_close(int fd) {
	if (fd >= 0) {
		close(fd);
	}
}

static inline int ms_getuid(void) {
	return (int)getuid();
}

#endif