module main

import os
import strconv
import time

#flag -I @VMODROOT
#include "sys.h"

fn C.ms_term_enter_raw() int
fn C.ms_term_exit_raw()
fn C.ms_stdout_write(buf &u8, len int)
fn C.ms_term_size(cols &int, rows &int) int
fn C.ms_stdin_read_key(timeout_ms int) int
fn C.ms_atci_open(path &u8) int
fn C.ms_atci_flush(fd int)
fn C.ms_atci_write(fd int, buf &u8, len int) int
fn C.ms_atci_read(fd int, timeout_ms int, buf &u8, cap int) int
fn C.ms_atci_close(fd int)
fn C.ms_getuid() int

const app_version = '1.0.0'

const key_none = 0
const key_enter = 1001
const key_esc = 1002
const key_tab = 1003
const key_backspace = 1004
const key_up = 1005
const key_down = 1006
const key_right = 1007
const key_left = 1008
const key_ctrl_c = 1009

const default_ports = ['/dev/radio/atci1', '/dev/radio/atci2']

enum Platform {
	mtk
	qcom
}

struct AtResult {
	cmd       string
	lines     []string
	ok        bool
	timed_out bool
	elapsed   i64
	err_msg   string
}

struct DeviceSupport {
mut:
	uid          int
	port_path    string
	real_path    string
	atci1_exists bool
	atci2_exists bool
	opened       bool
	at_alive     bool
	erxpath      string
	egmc_ok      bool
	rx_path      string
	nr_rx_path   string
	ch_lock      string
	opt_5g       string
	cesq_ok      bool
	ecell_ok     bool
	notes        []string
}

struct ChannelLockState {
mut:
	enabled   bool
	rat_code  int = 7
	gsm1900   int
	arfcn     string = '1300'
	cell_id   string
	lock_mode int
	raw       string
}

struct NeighborCell {
	rat     string
	earfcn  int
	freq    string
	pci     int
	sig_dbm int
	valid   bool
	raw     string
}

struct SignalSnap {
mut:
	has_rsrp  bool
	rsrp_dbm  int
	has_rsrq  bool
	rsrq_db   f64
	has_rssi  bool
	rssi_dbm  int
	has_rscp  bool
	rscp_dbm  int
	cells     []NeighborCell
	ecell_raw []string
	ecell_ok  bool
	elapsed   i64
}

struct MipiDevice {
	port   int
	usid   int
	reg_1d int
	reg_1e int
	reg_1f int
	man_id int
	vendor string
}

struct Modem {
mut:
	platform Platform = .mtk
	ports    []string = default_ports.clone()
	labels   []string
	port_idx int
	fd       int = -1
}

fn is_unsolicited_urc(line string) bool {
	return line.starts_with('+EOPS:') || line.starts_with('+CREG:')
		|| line.starts_with('+CEREG:') || line.starts_with('+C5GREG:')
		|| line.starts_with('+EGREG:') || line.starts_with('+ECSQ:')
		|| line.starts_with('+EIND:') || line.starts_with('+ESIMS:')
}

fn (mut m Modem) close() {
	if m.fd >= 0 {
		C.ms_atci_close(m.fd)
		m.fd = -1
	}
}

fn (m Modem) port_path() string {
	if m.ports.len == 0 {
		return ''
	}
	return m.ports[m.port_idx % m.ports.len]
}

fn (m Modem) port_name() string {
	if m.port_idx < m.labels.len && m.labels[m.port_idx].len > 0 {
		return m.labels[m.port_idx]
	}
	p := m.port_path()
	if p.ends_with('atci1') {
		return 'atci1'
	}
	if p.ends_with('atci2') {
		return 'atci2'
	}
	return os.base(p)
}

fn (mut m Modem) open_port(idx int) bool {
	m.close()
	if m.ports.len == 0 {
		return false
	}
	m.port_idx = idx % m.ports.len
	path := m.port_path()
	if !os.exists(path) {
		return false
	}
	fd := C.ms_atci_open(path.str)
	if fd < 0 {
		return false
	}
	m.fd = fd
	time.sleep(35 * time.millisecond)
	return true
}

fn (mut m Modem) drain(wait_ms int) {
	if m.fd < 0 {
		return
	}
	C.ms_atci_flush(m.fd)
	mut buf := [4096]u8{}
	for C.ms_atci_read(m.fd, wait_ms, &buf[0], buf.len) > 0 {
	}
}

fn (mut m Modem) send(cmd string, timeout_ms int, keep_urc bool) AtResult {
	if m.fd < 0 {
		if !m.open_port(m.port_idx) {
			return AtResult{
				cmd: cmd
				err_msg: 'open fail ${m.port_path()}'
			}
		}
	}

	time.sleep(25 * time.millisecond)
	m.drain(15)

	wire := if m.platform == .qcom { '${cmd}\r' } else { '${cmd}\r\n' }
	start := time.ticks()
	if C.ms_atci_write(m.fd, wire.str, wire.len) < 0 {
		m.close()
		return AtResult{
			cmd: cmd
			err_msg: 'write fail ${m.port_name()}'
		}
	}

	mut lines := []string{}
	mut cur := []u8{cap: 128}
	mut ok := false
	mut done := false
	cmd_upper := cmd.to_upper().trim_space()

	if cmd_upper.starts_with('AT+EGMC=0') {
		lines << 'ERR'
		return AtResult{
			cmd: cmd
			lines: lines
			ok: false
			timed_out: false
			elapsed: time.ticks() - start
		}
	}

	mut buf := [4096]u8{}
	for !done {
		elapsed := int(time.ticks() - start)
		rem := timeout_ms - elapsed
		if rem <= 0 {
			break
		}
		wait_ms := if rem > 60 { 60 } else { rem }
		n := C.ms_atci_read(m.fd, wait_ms, &buf[0], buf.len)
		if n < 0 {
			m.close()
			return AtResult{
				cmd: cmd
				lines: lines
				elapsed: time.ticks() - start
				err_msg: 'port closed'
			}
		}
		if n == 0 {
			continue
		}
		for i := 0; i < n; i++ {
			b := buf[i]
			if b == 13 {
				continue
			}
			if b == 10 {
				line := cur.bytestr().trim_space()
				cur.clear()
				if line.len == 0 || line.to_upper() == cmd_upper {
					continue
				}
				if !keep_urc && is_unsolicited_urc(line) {
					continue
				}
				if line == 'OK' {
					ok = true
					done = true
					break
				}
				if line == 'ERROR' || line.starts_with('+CME ERROR') || line.starts_with('+CMS ERROR') {
					lines << line
					ok = false
					done = true
					break
				}
				lines << line
			} else if cur.len < 1024 {
				cur << b
			}
		}
	}

	if cur.len > 0 {
		tail := cur.bytestr().trim_space()
		if tail.len > 0 && tail.to_upper() != cmd_upper {
			lines << tail
		}
	}

	return AtResult{
		cmd: cmd
		lines: lines
		ok: ok
		timed_out: !done
		elapsed: time.ticks() - start
	}
}

fn (mut m Modem) send_retry(cmd string, timeout_ms int, retries int, keep_urc bool) AtResult {
	mut last := AtResult{
		cmd: cmd
	}
	for attempt := 0; attempt <= retries; attempt++ {
		if attempt > 0 {
			time.sleep(60 * time.millisecond)
			if m.fd < 0 {
				m.open_port(m.port_idx)
			} else {
				m.drain(25)
			}
		}
		last = m.send(cmd, timeout_ms, keep_urc)
		if last.ok {
			return last
		}
		if !last.timed_out && last.err_msg.len == 0 {
			return last
		}
	}
	return last
}

fn (mut m Modem) probe() DeviceSupport {
	mut sup := DeviceSupport{
		uid: C.ms_getuid()
		atci1_exists: os.exists(default_ports[0])
		atci2_exists: os.exists(default_ports[1])
		port_path: m.port_path()
	}

	if !os.exists(m.port_path()) && m.ports.len > 1 {
		for i, p in m.ports {
			if os.exists(p) {
				m.port_idx = i
				sup.port_path = p
				break
			}
		}
	}

	if os.exists(sup.port_path) {
		sup.real_path = os.real_path(sup.port_path)
	}

	if sup.uid != 0 {
		sup.notes << 'not running as root (uid=${sup.uid}); /dev/radio/atci* needs root'
	}

	sup.opened = m.open_port(m.port_idx)
	if !sup.opened {
		sup.notes << 'failed to open ${sup.port_path}'
		return sup
	}

	r_at := m.send_retry('AT', 1000, 3, false)
	sup.at_alive = r_at.ok
	if !r_at.ok {
		reason := if r_at.err_msg.len > 0 {
			r_at.err_msg
		} else if r_at.timed_out {
			'timeout after retries'
		} else {
			'unexpected reply'
		}
		sup.notes << 'no OK on AT (${reason}; check other reader on ${sup.real_path})'
		return sup
	}

	r_rx := m.send_retry('AT+ERXPATH?', 1500, 1, false)
	for l in r_rx.lines {
		if l.starts_with('+ERXPATH:') {
			val := l.all_after('+ERXPATH:').trim_space()
			sup.erxpath = val
			if val == '255' {
				sup.egmc_ok = true
			}
		}
	}

	r_egmc := m.send_retry('AT+EGMC=0,"rx_path"', 1500, 1, false)
	for l in r_egmc.lines {
		if l.starts_with('+EGMC:') {
			sup.rx_path = l.all_after('+EGMC:').trim_space()
			sup.egmc_ok = true
		}
	}

	r_nr := m.send_retry('AT+EGMC=0,"nr_rx_path"', 1500, 1, false)
	for l in r_nr.lines {
		if l.starts_with('+EGMC:') {
			sup.nr_rx_path = l.all_after('+EGMC:').trim_space()
		}
	}

	r_chl := m.send_retry('AT+EMMCHLCK?', 1500, 1, false)
	for l in r_chl.lines {
		if l.starts_with('+EMMCHLCK:') {
			sup.ch_lock = l.all_after('+EMMCHLCK:').trim_space()
		}
	}

	r_5g := m.send_retry('AT+E5GOPT?', 1500, 1, false)
	for l in r_5g.lines {
		if l.starts_with('+E5GOPT:') {
			sup.opt_5g = l.all_after('+E5GOPT:').trim_space()
		}
	}

	r_cesq := m.send_retry('AT+CESQ', 1500, 1, false)
	sup.cesq_ok = r_cesq.ok

	r_ecell := m.send_retry('AT+ECELL', 1500, 1, false)
	for l in r_ecell.lines {
		if l.starts_with('+ECELL:') {
			sup.ecell_ok = true
		}
	}

	return sup
}

fn detect_platform() Platform {
	if os.exists(default_ports[0]) || os.exists(default_ports[1]) {
		return .mtk
	}
	devs := os.ls('/dev') or { return .mtk }
	for name in devs {
		if (name.starts_with('smd') && !name.contains('cntl'))
			|| name.starts_with('at_mdm') || name.starts_with('at_usb') {
			return .qcom
		}
	}
	return .mtk
}

fn busy_dev_paths() map[string]bool {
	mut busy := map[string]bool{}
	self_pid := '${os.getpid()}'
	entries := os.ls('/proc') or { return busy }
	for pid in entries {
		if pid == self_pid || pid.len == 0 || pid[0] < `0` || pid[0] > `9` {
			continue
		}
		fd_dir := '/proc/${pid}/fd'
		fds := os.ls(fd_dir) or { continue }
		for fd in fds {
			target := os.real_path('${fd_dir}/${fd}')
			if target.starts_with('/dev/') {
				busy[target] = true
			}
		}
	}
	return busy
}

fn qcom_candidates() []string {
	devs := os.ls('/dev') or { return []string{} }
	priority := ['smd8', 'smd11', 'smd7', 'at_mdm0', 'at_usb0']
	mut seen := map[string]bool{}
	mut out := []string{}
	for name in priority {
		p := '/dev/${name}'
		if os.exists(p) {
			out << p
			seen[name] = true
		}
	}
	mut rest := []string{}
	for name in devs {
		if name in seen || name.contains('cntl') {
			continue
		}
		if name.starts_with('smd') || name.starts_with('at_mdm') || name.starts_with('at_usb') {
			rest << '/dev/${name}'
		}
	}
	rest.sort()
	for p in rest {
		out << p
	}
	return out
}

fn extract_digits_line(lines []string) string {
	for l in lines {
		s := l.trim_space()
		if s.len < 8 {
			continue
		}
		mut all_num := true
		for c in s {
			if c < `0` || c > `9` {
				all_num = false
				break
			}
		}
		if all_num {
			return s
		}
	}
	return ''
}

fn (mut m Modem) discover_qcom() []string {
	mut notes := []string{}
	uid := C.ms_getuid()
	if uid != 0 {
		notes << 'uid=${uid} non-root'
	}
	busy := busy_dev_paths()
	cands := qcom_candidates()
	mut found_ports := []string{}
	mut found_ids := []string{}
	mut fallback_ports := []string{}

	for cand in cands {
		real := os.real_path(cand)
		if real in busy {
			notes << 'skip ${os.base(cand)} busy'
			continue
		}
		fallback_ports << cand
		m.ports = [cand]
		m.labels = []string{}
		m.port_idx = 0
		if !m.open_port(0) {
			continue
		}
		r_at := m.send_retry('AT', 450, 1, false)
		if r_at.ok {
			found_ports << cand
			r_imei := m.send('AT+CGSN', 800, false)
			r_imsi := m.send('AT+CIMI', 800, false)
			imei := extract_digits_line(r_imei.lines)
			imsi := extract_digits_line(r_imsi.lines)
			found_ids << '${imei}:${imsi}'
		}
		m.close()
	}

	if found_ports.len == 0 {
		m.ports = if fallback_ports.len > 0 { fallback_ports } else { ['/dev/smd8'] }
		m.labels = []string{}
		m.port_idx = 0
		notes << 'no qcom at reply'
		return notes
	}

	mut distinct_subs := false
	if found_ports.len > 1 && found_ids[0] != ':' {
		for i := 1; i < found_ids.len; i++ {
			if found_ids[i] != ':' && found_ids[i] != found_ids[0] {
				distinct_subs = true
				break
			}
		}
	}

	mut labels := []string{}
	for i, p in found_ports {
		base := os.base(p)
		if distinct_subs {
			labels << '${base}:sim${i + 1}'
		} else {
			labels << base
		}
	}

	m.ports = found_ports
	m.labels = labels
	m.port_idx = 0
	m.open_port(0)
	notes << 'ports: ' + labels.join(', ')
	return notes
}

fn (mut m Modem) probe_qcom_single() []string {
	mut notes := []string{}
	uid := C.ms_getuid()
	if uid != 0 {
		notes << 'uid=${uid} non-root'
	}
	m.labels = [os.base(m.port_path())]
	if !m.open_port(0) {
		notes << 'open fail ${m.port_path()}'
		return notes
	}
	r_at := m.send_retry('AT', 600, 1, false)
	if r_at.ok {
		notes << 'port: ${m.port_name()} ok'
	} else {
		m.close()
		notes << 'no at reply ${m.port_name()}'
	}
	return notes
}

fn parse_chlock_response(lines []string) ChannelLockState {
	mut st := ChannelLockState{}
	for l in lines {
		if l.starts_with('+EMMCHLCK:') {
			body := l.all_after('+EMMCHLCK:').trim_space()
			st.raw = body
			parts := body.split(',')
			if parts.len >= 1 {
				en := parse_i32_def(parts[0], 0)
				st.enabled = en == 1
				if st.enabled && parts.len >= 6 {
					st.rat_code = parse_i32_def(parts[1], 7)
					st.gsm1900 = parse_i32_def(parts[2], 0)
					st.arfcn = parts[3].trim_space()
					st.cell_id = parts[4].trim_space()
					lm := parse_i32_def(parts[5], -1)
					st.lock_mode = if lm == 0 {
						1
					} else if lm == 3 {
						2
					} else {
						0
					}
				}
			}
			break
		}
	}
	return st
}

fn (mut m Modem) poll_signal(try_ecell bool) SignalSnap {
	start := time.ticks()
	mut snap := SignalSnap{}

	r_cesq := m.send('AT+CESQ', 900, false)
	for l in r_cesq.lines {
		if l.starts_with('+CESQ:') {
			parts := l.all_after('+CESQ:').trim_space().split(',')
			if parts.len >= 6 {
				rxlev := parse_i32_def(parts[0], 99)
				rscp := parse_i32_def(parts[2], 255)
				rsrq := parse_i32_def(parts[4], 255)
				rsrp := parse_i32_def(parts[5], 255)
				if rxlev >= 0 && rxlev <= 63 {
					snap.has_rssi = true
					snap.rssi_dbm = rxlev - 110
				}
				if rscp >= 0 && rscp <= 96 {
					snap.has_rscp = true
					snap.rscp_dbm = rscp - 120
				}
				if rsrq >= 0 && rsrq <= 34 {
					snap.has_rsrq = true
					snap.rsrq_db = f64(rsrq) * 0.5 - 19.5
				}
				if rsrp >= 0 && rsrp <= 97 {
					snap.has_rsrp = true
					snap.rsrp_dbm = rsrp - 140
				}
			}
		}
	}

	r_csq := m.send('AT+CSQ', 900, false)
	for l in r_csq.lines {
		if l.starts_with('+CSQ:') {
			parts := l.all_after('+CSQ:').trim_space().split(',')
			if parts.len >= 1 {
				rssi := parse_i32_def(parts[0], 99)
				if rssi >= 0 && rssi <= 31 {
					snap.has_rssi = true
					snap.rssi_dbm = -113 + (rssi * 2)
				}
			}
		}
	}

	if try_ecell {
		r_ec := m.send('AT+ECELL', 1000, false)
		for l in r_ec.lines {
			if l.starts_with('+ECELL:') {
				snap.ecell_ok = true
				body := l.all_after('+ECELL:').trim_space()
				snap.ecell_raw << body
				parsed := parse_ecell_entries(body)
				for c in parsed {
					snap.cells << c
				}
			}
		}
	}

	snap.elapsed = time.ticks() - start
	return snap
}

fn parse_i32_def(s string, def int) int {
	v := strconv.parse_int(s.trim_space(), 10, 32) or { return def }
	return int(v)
}

fn parse_ecell_entries(body string) []NeighborCell {
	mut out := []NeighborCell{}
	mut pos := 0
	for {
		lb := body.index_after('[', pos) or { break }
		rb := body.index_after(']', lb + 1) or { break }
		pos = rb + 1
		chunk := body[lb + 1..rb].trim_space()
		if chunk.len == 0 {
			continue
		}
		parts := chunk.split(',')
		if parts.len >= 8 {
			act := parse_i32_def(parts[0], -1)
			rat_name := match act {
				0, 1 { '2G' }
				2, 3, 4 { '3G' }
				7, 8 { '4G' }
				11, 12 { '5G' }
				else { 'R${act}' }
			}
			pci := parse_i32_def(parts[5], -1)
			earfcn := parse_i32_def(parts[6], -1)
			sig := parse_i32_def(parts[7], -999)
			mut sig_dbm := sig
			if sig_dbm > 0 && sig_dbm <= 97 && rat_name == '4G' {
				sig_dbm = sig_dbm - 140
			} else if sig_dbm > 0 && sig_dbm <= 63 && rat_name == '2G' {
				sig_dbm = sig_dbm - 110
			}
			out << NeighborCell{
				rat: rat_name
				earfcn: earfcn
				freq: earfcn_to_mhz(rat_name, earfcn)
				pci: pci
				sig_dbm: sig_dbm
				valid: earfcn >= 0 && sig_dbm <= 0 && sig_dbm >= -150
				raw: chunk
			}
		} else {
			out << NeighborCell{
				raw: chunk
			}
		}
	}
	return out
}

fn earfcn_to_mhz(rat string, ch int) string {
	if ch < 0 {
		return '-'
	}
	if rat == '4G' || rat == 'LTE' {
		if ch >= 0 && ch <= 599 {
			f := 2110.0 + 0.1 * f64(ch)
			return 'B1 ${f:.1f}M'
		}
		if ch >= 1200 && ch <= 1949 {
			f := 1805.0 + 0.1 * f64(ch - 1200)
			return 'B3 ${f:.1f}M'
		}
		if ch >= 2750 && ch <= 3449 {
			f := 2620.0 + 0.1 * f64(ch - 2750)
			return 'B7 ${f:.1f}M'
		}
		if ch >= 3450 && ch <= 3799 {
			f := 925.0 + 0.1 * f64(ch - 3450)
			return 'B8 ${f:.1f}M'
		}
		if ch >= 6150 && ch <= 6449 {
			f := 791.0 + 0.1 * f64(ch - 6150)
			return 'B20 ${f:.1f}M'
		}
		if ch >= 9210 && ch <= 9659 {
			f := 758.0 + 0.1 * f64(ch - 9210)
			return 'B28 ${f:.1f}M'
		}
		if ch >= 37750 && ch <= 38249 {
			f := 2570.0 + 0.1 * f64(ch - 37750)
			return 'B38 ${f:.1f}M'
		}
		if ch >= 38650 && ch <= 39649 {
			f := 2300.0 + 0.1 * f64(ch - 38650)
			return 'B40 ${f:.1f}M'
		}
		if ch >= 39650 && ch <= 41589 {
			f := 2496.0 + 0.1 * f64(ch - 39650)
			return 'B41 ${f:.1f}M'
		}
	}
	return 'ch${ch}'
}

fn parse_erftx_val(lines []string) ?int {
	for l in lines {
		if l.starts_with('+ERFTX:') {
			parts := l.all_after('+ERFTX:').trim_space().split(',')
			if parts.len >= 3 {
				v := strconv.parse_int(parts[2].trim_space(), 10, 32) or { continue }
				return int(v)
			}
		}
	}
	return none
}

fn mipi_vendor_name(man_id int) string {
	return match man_id {
		0x01A5 { 'Skyworks' }
		0x03AA { 'Maxscend' }
		0x0134 { 'Qorvo' }
		0x0217 { 'Qualcomm' }
		0x0107 { 'Murata' }
		0x011A { 'RFMD/Qorvo' }
		0x0238 { 'Broadcom' }
		0x039B { 'MediaTek' }
		0x020C { 'Vanchip' }
		0x0326 { 'SmarterMicro' }
		else {
			match man_id & 0xff {
				0xA5 { 'Skyworks?' }
				0xAA { 'Maxscend?' }
				else { 'unknown' }
			}
		}
	}
}