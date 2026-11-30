module main

import os
import strconv
import strings
import time

enum View {
	preflight
	menu
	rf_live
	chlock
	antenna
	force_tx
	band_5g
	band_select
	rx_mimo
	probe
	mipi_cfg
	mipi_run
	mipi_dump
	ant_tuner
	gsm_tx
	lte_tx
	nr_tx
	digrf
	console
	reset_confirm
}

enum ActiveTx {
	idle
	gsm
	lte
	nr
	digrf
}

struct BandPreset {
	label  string
	band   int
	freq   int
	is_fdd int
}

struct GsmPreset {
	label   string
	band    int
	ch      int
	pcl_min int // lower PCL = higher power
	pcl_max int // highest PCL = minimum TX power
}

struct MaskOpt {
	val   int
	label string
}

struct BandEntry {
	rat   int
	word  int
	bit   int
	label string
mut:
	enabled bool
}

struct BandState {
mut:
	tab        int
	sel        int
	scroll     int
	lte_extend bool
	has_nr     bool
	nr_words   int
	epbse_sup  [10]u32
	epbse_cur  [10]u32
	epbse_orig [10]u32
	nr_sup     []u32
	nr_cur     []u32
	nr_orig    []u32
	entries    []BandEntry
	loaded     bool
}

struct RxMimoState {
mut:
	field   int
	vals    [6]int
	current string
}

struct ForceTxState {
mut:
	field    int
	scope    int
	mode     int
	rat_i    int = 2
	band     string = '3'
	state_tx int
	state_rx int
}

struct TunerState {
mut:
	field     int
	dat_on    bool
	dat_idx   int
	bpi_d1    u64
	bpi_d2    u64
	bpi_valid bool
}

const band_rat_names = ['GSM', 'UMTS', 'LTE', 'NR']

const rx_mimo_labels = [
	'Feature enable',
	'4x4 MIMO',
	'4x4 MIMO under CCA',
	'RAS 4Rx-2Rx',
	'RAS 4Rx-2Rx under CCA',
	'RAS 2Rx-1Rx',
]

const tas_rats = [
	['GSM', '1'],
	['UMTS', '2'],
	['LTE', '3'],
	['C2K', '4'],
	['NR', '5'],
	['LTE_TDD', '6'],
]

const tas_modes = ['Disable', 'Enable', 'Read']

const tas_scopes = ['By band (temp)', 'By RAT (NVRAM!)']

// RfDesenseService.java & RfDesenseGsmPowerControl.java values
const gsm_presets = [
	GsmPreset{'GSM 850   ch 190', 128, 190, 12, 19},
	GsmPreset{'GSM 900   ch  62', 2, 62, 12, 19},
	GsmPreset{'GSM 1800  ch 700', 8, 700, 10, 15},
	GsmPreset{'GSM 1900  ch 661', 16, 661, 10, 15},
]

const lte_presets = [
	BandPreset{'B3  FDD  1747.5 MHz', 3, 17475, 1},
	BandPreset{'B1  FDD  1950.0 MHz', 1, 19500, 1},
	BandPreset{'B7  FDD  2535.0 MHz', 7, 25350, 1},
	BandPreset{'B8  FDD   897.5 MHz', 8, 8975, 1},
	BandPreset{'B38 TDD  2595.0 MHz', 38, 25950, 0},
]

const nr_presets = [
	BandPreset{'n1   1950.0 MHz', 1, 1950000, 1},
	BandPreset{'n3   1747.5 MHz', 3, 1747500, 1},
	BandPreset{'n7   2535.0 MHz', 7, 2535000, 1},
	BandPreset{'n28   725.5 MHz', 28, 725500, 1},
	BandPreset{'n41  2593.0 MHz', 41, 2593000, 0},
	BandPreset{'n78  3500.0 MHz', 78, 3500000, 0},
]

// ChannelLock.java RAT codes
const chlock_rats = [
	['LTE', '7'],
	['NR', '11'],
	['UMTS', '2'],
	['GSM', '0'],
]

// ChannelLock.java lockMode options
const chlock_modes = [
	'Unchanged',
	'Idle only (0)',
	'Idle + Connected (3)',
]

// AntennaActivity.java valid 4Rx masks
const ant_4rx_masks = [
	MaskOpt{15, 'all 4 (Rx0+1+2+3)'},
	MaskOpt{1, 'Rx0 only'},
	MaskOpt{2, 'Rx1 only'},
	MaskOpt{4, 'Rx2 only'},
	MaskOpt{8, 'Rx3 only'},
	MaskOpt{3, 'Rx0+Rx1'},
	MaskOpt{5, 'Rx0+Rx2'},
	MaskOpt{6, 'Rx1+Rx2'},
	MaskOpt{9, 'Rx0+Rx3'},
	MaskOpt{10, 'Rx1+Rx3'},
	MaskOpt{12, 'Rx2+Rx3'},
]

const ant_2rx_masks = [
	MaskOpt{3, 'Rx0+Rx1'},
	MaskOpt{1, 'Rx0 only'},
	MaskOpt{2, 'Rx1 only'},
]

const opt_5g_modes = [
	['1', 'NSA only'],
	['3', 'SA only'],
	['5', 'SA + NSA'],
	['7', 'Auto'],
]

const menu_items = [
	['Live RF monitor', 'safe'],
	['Channel lock', 'config'],
	['Antenna RX control', 'config'],
	['Force TX ant (TAS)', 'config'],
	['5G / CA / Bands', 'config'],
	['Probe device', 'safe'],
	['MIPI RFFE bus scan', 'offline'],
	['Antenna tuner (BPI/DAT)', 'offline'],
	['GSM 2G TX', 'offline'],
	['LTE single-tone TX', 'offline'],
	['NR single-tone TX', 'offline'],
	['DigRF loopback', 'offline'],
	['Raw AT console', 'direct'],
	['Reset modem', 'offline'],
]

struct App {
mut:
	modem      Modem
	sup        DeviceSupport
	view       View = .preflight
	cols       int = 80
	rows       int = 24
	running    bool = true
	menu_idx   int
	status_msg string
	log_lines  []string

	// RF monitor
	rf_snap      SignalSnap
	rf_hist      []int
	rf_min       int
	rf_max       int
	rf_has_mm    bool
	rf_paused    bool
	rf_last_poll i64

	// Channel lock
	cl_field   int
	cl_rat_i   int
	cl_gsm1900 int
	cl_arfcn   string = '1300'
	cl_pci     string
	cl_mode_i  int
	cl_state   ChannelLockState

	// Antenna RX path control
	ant_field   int
	ant_force   bool
	ant_2rx_i   int
	ant_4rx_i   int
	ant_current string
	ftx         ForceTxState
	tuner       TunerState

	// 5G / CA
	b5_field int
	b5_opt_i int = 2
	b5_ca_on int = 1
	b5_hpue  int
	b5_info  []string
	bs       BandState
	mimo     RxMimoState

	// MIPI state
	mipi_max_port  int = 1
	mipi_devs      []MipiDevice
	mipi_sel       int
	mipi_progress  string
	mipi_done      bool
	mipi_dump_dev  MipiDevice
	mipi_dump_regs []int
	mipi_dump_ext  bool
	mipi_dump_page int

	// TX state
	tx_active ActiveTx = .idle
	tx_field  int
	gsm_field int
	gsm_idx   int
	gsm_pcl   int = 19
	gsm_tsc   int
	gsm_pat   int
	lte_idx   int
	lte_power int = -40
	nr_idx    int
	nr_power  int = -40

	// Raw console
	con_input  string
	con_log    []string
	con_hist   []string
	con_hist_i int
	con_urc    bool
}

fn ok_err(ok bool) string {
	return if ok { 'OK' } else { 'ERR' }
}

fn rep(c u8, n int) string {
	if n <= 0 {
		return ''
	}
	return strings.repeat(c, n)
}

fn clip(s string, max_w int) string {
	if max_w <= 0 {
		return ''
	}
	r := s.runes()
	if r.len <= max_w {
		return s
	}
	if max_w <= 2 {
		return r[..max_w].string()
	}
	return r[..max_w - 1].string() + '~'
}

fn pad_right(s string, width int) string {
	c := clip(s, width)
	rlen := c.runes().len
	if rlen >= width {
		return c
	}
	return c + rep(` `, width - rlen)
}

fn meter_bar(val int, min_v int, max_v int, width int) string {
	if width <= 2 {
		return ''
	}
	mut v := val
	if v < min_v {
		v = min_v
	}
	if v > max_v {
		v = max_v
	}
	span := if max_v > min_v { max_v - min_v } else { 1 }
	filled := ((v - min_v) * width) / span
	return '[' + rep(`#`, filled) + rep(`-`, width - filled) + ']'
}

fn (mut a App) update_size() {
	mut c := 80
	mut r := 24
	C.ms_term_size(&c, &r)
	a.cols = if c < 38 { 38 } else { c }
	a.rows = if r < 15 { 15 } else { r }
}

fn (mut a App) flush_frame(mut sb strings.Builder) {
	out := sb.str()
	C.ms_stdout_write(out.str, out.len)
}

fn (mut a App) draw_chrome(mut sb strings.Builder, subtitle string, footer string) {
	sb.write_string('\x1b[2J\x1b[H\x1b[0m')
	right := '[${a.modem.port_name()}]'
	left := if subtitle.len > 0 { ' mediashit / ${subtitle}' } else { ' mediashit v${app_version}' }
	gap := a.cols - left.runes().len - right.runes().len - 1
	header := if gap > 0 {
		left + rep(` `, gap) + right + ' '
	} else {
		pad_right(left + ' ' + right, a.cols)
	}
	sb.write_string('\x1b[7m\x1b[1m${header}\x1b[0m\r\n')

	sb.write_string('\x1b[${a.rows};1H\x1b[2m')
	sb.write_string(clip(' ${footer}', a.cols))
	sb.write_string('\x1b[0m')

	if a.status_msg.len > 0 {
		sb.write_string('\x1b[${a.rows - 1};1H\x1b[2m')
		sb.write_string(clip(' ${a.status_msg}', a.cols))
		sb.write_string('\x1b[0m')
	}

	sb.write_string('\x1b[3;1H')
}

fn (mut a App) line(mut sb strings.Builder, text string) {
	sb.write_string(clip(text, a.cols))
	sb.write_string('\r\n')
}

fn (mut a App) hr(mut sb strings.Builder) {
	w := if a.cols > 2 { a.cols - 2 } else { a.cols }
	sb.write_string(' \x1b[2m' + rep(`-`, w) + '\x1b[0m\r\n')
}

fn (mut a App) render_preflight(mut sb strings.Builder) {
	a.draw_chrome(mut sb, 'preflight', 'enter menu  tab port  r re-probe  q quit')
	a.line(mut sb, ' \x1b[1mDevice support check\x1b[0m')
	a.hr(mut sb)
	uid_s := if a.sup.uid == 0 { '0 (root)' } else { '${a.sup.uid} (non-root)' }
	p1 := if a.sup.atci1_exists { 'ok' } else { 'no' }
	p2 := if a.sup.atci2_exists { 'ok' } else { 'no' }
	target := if a.sup.real_path.len > 0 { a.sup.real_path } else { '-' }
	at_s := if a.sup.at_alive { 'OK' } else { 'FAIL' }
	egmc_s := if a.sup.egmc_ok { 'yes' } else { 'no' }
	erx_s := if a.sup.erxpath.len > 0 { a.sup.erxpath } else { '-' }
	rxp_s := if a.sup.rx_path.len > 0 { a.sup.rx_path } else { '-' }
	chl_s := if a.sup.ch_lock.len > 0 { a.sup.ch_lock } else { '-' }
	g5_s := if a.sup.opt_5g.len > 0 { 'opt ${a.sup.opt_5g}' } else { '-' }
	cesq_s := if a.sup.cesq_ok { 'ok' } else { 'no' }
	ecell_s := if a.sup.ecell_ok { 'ok' } else { 'no' }

	a.line(mut sb, ' uid        : ${uid_s}')
	a.line(mut sb, ' ports      : atci1=${p1}  atci2=${p2}')
	a.line(mut sb, ' active     : ${a.sup.port_path} -> ${target}')
	a.line(mut sb, ' AT ping    : ${at_s}')
	a.line(mut sb, ' ERXPATH    : ${erx_s}  (EGMC: ${egmc_s})')
	a.line(mut sb, ' rx_path    : ${rxp_s}')
	a.line(mut sb, ' EMMCHLCK   : ${chl_s}')
	a.line(mut sb, ' E5GOPT     : ${g5_s}')
	a.line(mut sb, ' RF monitor : CESQ=${cesq_s}  ECELL=${ecell_s}')
	if a.sup.notes.len > 0 {
		a.hr(mut sb)
		for n in a.sup.notes {
			a.line(mut sb, ' ! ${n}')
		}
	}
}

fn (mut a App) render_menu(mut sb strings.Builder) {
	a.draw_chrome(mut sb, '', 'up/down move  enter open  tab port  q quit')
	egmc := if a.sup.egmc_ok { 'yes' } else { 'no' }
	g5 := if a.sup.opt_5g.len > 0 { a.sup.opt_5g } else { '-' }
	alive := if a.sup.at_alive { 'ok' } else { 'err' }
	sb.write_string(' \x1b[2mat:${alive}  egmc:${egmc}  5g:${g5}  dev:${a.sup.real_path}\x1b[0m\r\n')
	a.hr(mut sb)

	inner_w := if a.cols > 4 { a.cols - 4 } else { a.cols }
	for i, item in menu_items {
		label := '${i + 1:2}. ${item[0]}'
		tag := '[${item[1]}]'
		gap := inner_w - label.runes().len - tag.runes().len
		row_txt := if gap > 1 {
			label + rep(` `, gap) + tag
		} else {
			clip('${label} ${tag}', inner_w)
		}
		if i == a.menu_idx {
			sb.write_string(' \x1b[7m> ${pad_right(row_txt, inner_w)} \x1b[0m\r\n')
		} else {
			sb.write_string('   ${row_txt}\r\n')
		}
	}
}

fn (mut a App) render_rf_live(mut sb strings.Builder) {
	p_tag := if a.rf_paused { 'PAUSED' } else { 'LIVE 1s' }
	mm := if a.rf_has_mm { '  min:${a.rf_min} max:${a.rf_max}' } else { '' }
	a.draw_chrome(mut sb, 'rf monitor', 'space pause  r sample  tab port  esc menu')
	a.line(mut sb, ' \x1b[1mServing RF\x1b[0m \x1b[2m[${p_tag} ${a.rf_snap.elapsed}ms${mm}]\x1b[0m')
	a.hr(mut sb)

	bar_w := if a.cols > 38 { 20 } else { 12 }
	if a.rf_snap.has_rsrp {
		b := meter_bar(a.rf_snap.rsrp_dbm, -130, -55, bar_w)
		a.line(mut sb, ' RSRP  ${a.rf_snap.rsrp_dbm:4} dBm  ${b}')
	} else {
		a.line(mut sb, ' RSRP   n/a')
	}
	if a.rf_snap.has_rsrq {
		b := meter_bar(int(a.rf_snap.rsrq_db), -20, -3, bar_w)
		a.line(mut sb, ' RSRQ  ${a.rf_snap.rsrq_db:5.1f} dB  ${b}')
	} else {
		a.line(mut sb, ' RSRQ   n/a')
	}
	if a.rf_snap.has_rssi {
		b := meter_bar(a.rf_snap.rssi_dbm, -113, -51, bar_w)
		a.line(mut sb, ' RSSI  ${a.rf_snap.rssi_dbm:4} dBm  ${b}')
	} else {
		a.line(mut sb, ' RSSI   n/a')
	}

	a.hr(mut sb)
	plot_w := if a.cols > 14 {
		w := a.cols - 10
		if w > 36 { 36 } else { w }
	} else {
		12
	}
	levels := [-65, -85, -105, -125]
	for lvl in levels {
		mut row := strings.new_builder(plot_w)
		start := if a.rf_hist.len > plot_w { a.rf_hist.len - plot_w } else { 0 }
		pad_left := plot_w - (a.rf_hist.len - start)
		for _ in 0 .. pad_left {
			row.write_u8(`.`)
		}
		for i := start; i < a.rf_hist.len; i++ {
			row.write_u8(if a.rf_hist[i] >= lvl { `#` } else { `.` })
		}
		a.line(mut sb, ' ${lvl:4} |${row.str()}|')
	}

	a.hr(mut sb)
	a.line(mut sb, ' \x1b[1mSurrounding channels (AT+ECELL)\x1b[0m')
	if !a.rf_snap.ecell_ok {
		a.line(mut sb, ' \x1b[2mECELL not reported by this baseband\x1b[0m')
	} else if a.rf_snap.cells.len > 0 {
		max_cells := a.rows - 16
		limit := if max_cells > 0 { max_cells } else { 2 }
		for i, c in a.rf_snap.cells {
			if i >= limit {
				break
			}
			if c.valid {
				mb := meter_bar(c.sig_dbm, -130, -55, 10)
				a.line(mut sb, ' ${c.rat:<2} ${c.freq:<11} pci:${c.pci:<3} ${c.sig_dbm:4} ${mb}')
			} else {
				a.line(mut sb, ' ${c.raw}')
			}
		}
	} else {
		for l in a.rf_snap.ecell_raw {
			a.line(mut sb, ' ${l}')
		}
	}
}

fn (mut a App) chlock_cmd() string {
	rat_code := chlock_rats[a.cl_rat_i][1]
	arfcn := if a.cl_arfcn.len > 0 { a.cl_arfcn } else { '0' }
	mut cmd := 'AT+EMMCHLCK=1,${rat_code},${a.cl_gsm1900},${arfcn}'
	if a.cl_mode_i == 0 {
		if a.cl_pci.len > 0 {
			cmd += ',${a.cl_pci}'
		}
	} else if a.cl_mode_i == 1 {
		cmd += ',${a.cl_pci},0'
	} else {
		cmd += ',${a.cl_pci},3'
	}
	return cmd
}

fn (mut a App) render_chlock(mut sb strings.Builder) {
	a.draw_chrome(mut sb, 'channel lock', 'up/down field  0-9 edit  y lock  u unlock  r reset  esc menu')
	st := if a.cl_state.raw.len > 0 { a.cl_state.raw } else { '-' }
	a.line(mut sb, ' current : ${st}')
	a.hr(mut sb)

	rat_lbl := '${chlock_rats[a.cl_rat_i][0]} (${chlock_rats[a.cl_rat_i][1]})'
	g1900 := if a.cl_gsm1900 == 1 { 'Yes (1)' } else { 'No (0)' }
	mhz := earfcn_to_mhz(chlock_rats[a.cl_rat_i][0], parse_i32_def(a.cl_arfcn, -1))
	rows_txt := [
		' rat      : < ${rat_lbl} >',
		' gsm1900  : < ${g1900} >',
		' arfcn    : ${a.cl_arfcn}_  (${mhz})',
		' cell/pci : ${a.cl_pci}_',
		' mode     : < ${chlock_modes[a.cl_mode_i]} >',
	]
	for i, txt in rows_txt {
		if i == a.cl_field {
			sb.write_string(' \x1b[7m${pad_right(txt, a.cols - 2)}\x1b[0m\r\n')
		} else {
			a.line(mut sb, txt)
		}
	}

	a.hr(mut sb)
	a.line(mut sb, ' \x1b[2mcmd: ${a.chlock_cmd()}\x1b[0m')
	a.line(mut sb, ' \x1b[2mnote: toggle Airplane Mode or press [r] to apply lock\x1b[0m')
	if a.log_lines.len > 0 {
		a.hr(mut sb)
		max_l := a.rows - 16
		start := if max_l > 0 && a.log_lines.len > max_l { a.log_lines.len - max_l } else { 0 }
		for i := start; i < a.log_lines.len; i++ {
			a.line(mut sb, ' ${a.log_lines[i]}')
		}
	}
}

fn (mut a App) ant_cmd() string {
	if !a.ant_force {
		return 'AT+EGMC=1,"rx_path",0'
	}
	m2 := ant_2rx_masks[a.ant_2rx_i].val
	m4 := ant_4rx_masks[a.ant_4rx_i].val
	return 'AT+EGMC=1,"rx_path",1,1,${m2},${m4},${m2},${m4}'
}

fn (mut a App) render_antenna(mut sb strings.Builder) {
	a.draw_chrome(mut sb, 'antenna rx', 'up/down field  left/right change  enter apply  r refresh  esc menu')
	cur := if a.ant_current.len > 0 { a.ant_current } else { '-' }
	a.line(mut sb, ' current : ${cur}')
	a.hr(mut sb)

	f_s := if a.ant_force { 'ENABLE (1)' } else { 'DISABLE (0)' }
	m2 := ant_2rx_masks[a.ant_2rx_i]
	m4 := ant_4rx_masks[a.ant_4rx_i]
	rows_txt := [
		' force rx : < ${f_s} >',
		' 2Rx mask : < ${m2.val} - ${m2.label} >',
		' 4Rx mask : < ${m4.val} - ${m4.label} >',
	]
	for i, txt in rows_txt {
		if i == a.ant_field {
			sb.write_string(' \x1b[7m${pad_right(txt, a.cols - 2)}\x1b[0m\r\n')
		} else {
			a.line(mut sb, txt)
		}
	}
	a.hr(mut sb)
	a.line(mut sb, ' \x1b[2mcmd: ${a.ant_cmd()}\x1b[0m')
	if a.log_lines.len > 0 {
		a.hr(mut sb)
		max_l := a.rows - 13
		start := if max_l > 0 && a.log_lines.len > max_l { a.log_lines.len - max_l } else { 0 }
		for i := start; i < a.log_lines.len; i++ {
			a.line(mut sb, ' ${a.log_lines[i]}')
		}
	}
}

fn (a App) force_tx_cmd() !string {
	rat := parse_i32_def(tas_rats[a.ftx.rat_i][1], 3)
	st_tx := if a.ftx.mode == 1 { '${a.ftx.state_tx}' } else { '' }
	st_rx := if a.ftx.mode == 1 { '${a.ftx.state_rx}' } else { '' }

	if rat == 6 {
		if a.ftx.mode == 2 {
			return error('LTE_TDD does not support Read mode')
		}
		return 'AT+EGMC=1,"lte_tdd_tx_rx",${a.ftx.mode},${st_tx},${st_rx}'
	}

	if a.ftx.scope == 0 && a.ftx.band.len == 0 {
		return error('band cannot be empty in By band mode')
	}

	if rat == 5 {
		if a.ftx.scope == 0 {
			return 'AT+EGMC=1,"NrForceTxRx",${a.ftx.mode + 3},${st_tx},${st_rx},${a.ftx.band}'
		}
		return 'AT+EGMC=1,"NrForceTxRx",${a.ftx.mode},${st_tx},${st_rx},1'
	}

	if a.ftx.scope == 0 {
		return 'AT+ETXANT=${a.ftx.mode + 3},${rat},${st_tx},${a.ftx.band}'
	}
	return 'AT+ETXANT=${a.ftx.mode},${rat},${st_tx},,1'
}

fn (mut a App) render_force_tx(mut sb strings.Builder) {
	a.draw_chrome(mut sb, 'force tx ant', 'up/down field  left/right change  0-9 band  y/enter send  esc menu')
	rat_lbl := '${tas_rats[a.ftx.rat_i][0]} (${tas_rats[a.ftx.rat_i][1]})'
	rows_txt := [
		' scope    : < ${tas_scopes[a.ftx.scope]} >',
		' mode     : < ${tas_modes[a.ftx.mode]} >',
		' rat      : < ${rat_lbl} >',
		' band     : ${a.ftx.band}_',
		' state tx : < ${a.ftx.state_tx} >  (0..23)',
		' state rx : < ${a.ftx.state_rx} >  (NR / LTE_TDD)',
	]
	for i, txt in rows_txt {
		if i == a.ftx.field {
			sb.write_string(' \x1b[7m${pad_right(txt, a.cols - 2)}\x1b[0m\r\n')
		} else {
			a.line(mut sb, txt)
		}
	}
	a.hr(mut sb)
	mut cmd_err := ''
	cmd := a.force_tx_cmd() or {
		cmd_err = err.msg()
		''
	}
	if cmd_err.len > 0 {
		a.line(mut sb, ' \x1b[1m! ${cmd_err}\x1b[0m')
	} else {
		a.line(mut sb, ' \x1b[2mcmd: ${cmd}\x1b[0m')
	}
	if a.ftx.scope == 1 && a.ftx.rat_i != 5 {
		a.line(mut sb, ' \x1b[1mWarning:\x1b[0m By RAT writes force state to NVRAM!')
	}
	if a.log_lines.len > 0 {
		a.hr(mut sb)
		max_l := a.rows - 15
		start := if max_l > 0 && a.log_lines.len > max_l { a.log_lines.len - max_l } else { 0 }
		for i := start; i < a.log_lines.len; i++ {
			a.line(mut sb, ' ${a.log_lines[i]}')
		}
	}
}

fn (mut a App) handle_force_tx_key(k int) {
	match k {
		key_esc, `q` {
			a.view = .menu
		}
		key_up, `k` {
			a.ftx.field = if a.ftx.field > 0 { a.ftx.field - 1 } else { 5 }
		}
		key_down, `j` {
			a.ftx.field = (a.ftx.field + 1) % 6
		}
		key_left, `h` {
			match a.ftx.field {
				0 { a.ftx.scope = 1 - a.ftx.scope }
				1 { a.ftx.mode = if a.ftx.mode > 0 { a.ftx.mode - 1 } else { tas_modes.len - 1 } }
				2 { a.ftx.rat_i = if a.ftx.rat_i > 0 { a.ftx.rat_i - 1 } else { tas_rats.len - 1 } }
				4 { a.ftx.state_tx = if a.ftx.state_tx > 0 { a.ftx.state_tx - 1 } else { 23 } }
				5 { a.ftx.state_rx = if a.ftx.state_rx > 0 { a.ftx.state_rx - 1 } else { 23 } }
				else {}
			}
		}
		key_right, `l` {
			match a.ftx.field {
				0 { a.ftx.scope = 1 - a.ftx.scope }
				1 { a.ftx.mode = (a.ftx.mode + 1) % tas_modes.len }
				2 { a.ftx.rat_i = (a.ftx.rat_i + 1) % tas_rats.len }
				4 { a.ftx.state_tx = (a.ftx.state_tx + 1) % 24 }
				5 { a.ftx.state_rx = (a.ftx.state_rx + 1) % 24 }
				else {}
			}
		}
		key_backspace {
			if a.ftx.field == 3 && a.ftx.band.len > 0 {
				a.ftx.band = a.ftx.band[..a.ftx.band.len - 1]
			}
		}
		`y`, `Y`, key_enter {
			cmd := a.force_tx_cmd() or {
				a.status_msg = err.msg()
				return
			}
			r := a.modem.send(cmd, 2000, false)
			a.log_lines << '> ${cmd} -> ${ok_err(r.ok)}'
			for l in r.lines {
				a.log_lines << '  ${l}'
			}
		}
		else {
			if a.ftx.field == 3 && k >= `0` && k <= `9` && a.ftx.band.len < 4 {
				a.ftx.band += u8(k).ascii_str()
			}
		}
	}
}

fn (mut a App) render_band_5g(mut sb strings.Builder) {
	a.draw_chrome(mut sb, '5g / ca / bands', 'up/down field  left/right change  enter apply  b bands  m mimo  r refresh  esc menu')
	ca_s := if a.b5_ca_on == 1 { '1 (ON)' } else { '0 (OFF)' }
	hp_s := if a.b5_hpue == 1 { '1 (ON)' } else { '0 (OFF)' }
	rows_txt := [
		' 5G option (E5GOPT)   : < ${opt_5g_modes[a.b5_opt_i][0]} (${opt_5g_modes[a.b5_opt_i][1]}) >',
		' LTE CA    (ECASW)    : < ${ca_s} >',
		' LTE HPUE  (SBP_HPUE) : < ${hp_s} >',
	]
	for i, txt in rows_txt {
		if i == a.b5_field {
			sb.write_string(' \x1b[7m${pad_right(txt, a.cols - 2)}\x1b[0m\r\n')
		} else {
			a.line(mut sb, txt)
		}
	}
	a.hr(mut sb)
	max_l := a.rows - 10
	limit := if max_l > 0 { max_l } else { 4 }
	for i, l in a.b5_info {
		if i >= limit {
			break
		}
		a.line(mut sb, ' ${l}')
	}
}

fn (a App) mimo_eff_vals() [6]int {
	mut v := a.mimo.vals
	if v[0] == 0 {
		return [6]int{}
	}
	if v[1] == 0 {
		v[2] = 0
	}
	if v[3] == 0 {
		v[4] = 0
	}
	return v
}

fn (a App) mimo_cmd() string {
	v := a.mimo_eff_vals()
	return 'AT+EGMC=1,"rx_mimo_set",${v[0]},${v[1]},${v[2]},${v[3]},${v[4]},${v[5]}'
}

fn (mut a App) refresh_rx_mimo() {
	r := a.modem.send('AT+EGMC=0,"rx_mimo_set"', 1500, false)
	a.mimo.current = if r.lines.len > 0 { r.lines[0] } else { ok_err(r.ok) }
	for l in r.lines {
		if l.starts_with('+EGMC:') {
			parts := l.all_after('+EGMC:').replace(' ', '').split(',')
			if parts.len >= 7 {
				for i in 0 .. 6 {
					a.mimo.vals[i] = if parse_i32_def(parts[i + 1], 0) != 0 { 1 } else { 0 }
				}
			}
		}
	}
}

fn (mut a App) render_rx_mimo(mut sb strings.Builder) {
	a.draw_chrome(mut sb, 'lte rx mimo', 'up/down move  space toggle  y/enter apply  r refresh  R reboot  esc back')
	cur := if a.mimo.current.len > 0 { a.mimo.current } else { '-' }
	a.line(mut sb, ' current : ${cur}')
	a.hr(mut sb)

	v := a.mimo_eff_vals()
	for i, lbl in rx_mimo_labels {
		chk := if v[i] != 0 { '[x]' } else { '[ ]' }
		txt := ' ${chk} ${lbl}'
		if i == a.mimo.field {
			sb.write_string(' \x1b[7m${pad_right(txt, a.cols - 2)}\x1b[0m\r\n')
		} else {
			a.line(mut sb, txt)
		}
	}
	a.hr(mut sb)
	a.line(mut sb, ' \x1b[2mcmd: ${a.mimo_cmd()}\x1b[0m')
	a.line(mut sb, ' \x1b[2mnote: reboot modem [R] after applying\x1b[0m')
}

fn (mut a App) handle_rx_mimo_key(k int) {
	match k {
		key_esc, `q` {
			a.view = .band_5g
			a.refresh_band_5g()
		}
		key_up, `k` {
			a.mimo.field = if a.mimo.field > 0 { a.mimo.field - 1 } else { 5 }
		}
		key_down, `j` {
			a.mimo.field = (a.mimo.field + 1) % 6
		}
		` `, key_left, key_right, `h`, `l` {
			a.mimo.vals[a.mimo.field] = 1 - a.mimo.vals[a.mimo.field]
		}
		`y`, `Y`, key_enter {
			cmd := a.mimo_cmd()
			r := a.modem.send(cmd, 2000, false)
			a.status_msg = '${cmd} -> ${ok_err(r.ok)} (press R to reboot modem)'
			a.refresh_rx_mimo()
		}
		`r` {
			a.refresh_rx_mimo()
		}
		`R` {
			r := a.modem.send('AT+CFUN=1,1', 2500, false)
			a.status_msg = 'AT+CFUN=1,1 -> ${ok_err(r.ok)}'
		}
		else {}
	}
}

fn gsm_bit_label(bit int) string {
	return match bit {
		1 { 'EGSM 900' }
		3 { 'DCS 1800' }
		4 { 'PCS 1900' }
		7 { 'GSM 850' }
		else { 'GSM bit ${bit}' }
	}
}

fn parse_epbse_words(lines []string) ([10]u32, int, bool) {
	mut out := [10]u32{}
	for l in lines {
		if l.starts_with('+EPBSE:') {
			clean := l.all_after('+EPBSE:').replace('(', '').replace(')', '').trim_space()
			parts := clean.split(',')
			mut count := 0
			for i := 0; i < parts.len && i < 10; i++ {
				p := parts[i].trim_space()
				if p.len > 0 {
					out[i] = u32(strconv.parse_uint(p, 10, 32) or { 0 })
					count = i + 1
				}
			}
			return out, count, count > 0
		}
	}
	return out, 0, false
}

fn parse_epbseh_nr(lines []string, force_words int) ([]u32, bool) {
	for l in lines {
		if l.starts_with('+EPBSEH:') {
			parts := l.all_after('+EPBSEH:').trim_space().split(',')
			if parts.len < 4 {
				continue
			}
			mut hex_s := parts[3].trim_space().replace('"', '')
			if hex_s.len == 0 {
				return []u32{}, false
			}
			words := if force_words > 0 {
				force_words
			} else {
				(hex_s.len + 7) / 8
			}
			target_len := words * 8
			if hex_s.len < target_len {
				hex_s = rep(`0`, target_len - hex_s.len) + hex_s
			}
			mut out := []u32{len: words}
			for i := 0; i < words; i++ {
				chunk := hex_s[i * 8..(i + 1) * 8]
				out[i] = u32(strconv.parse_uint(chunk, 16, 32) or { 0 })
			}
			return out, true
		}
	}
	return []u32{}, false
}

fn any_u32_nonzero(arr []u32) bool {
	for v in arr {
		if v != 0 {
			return true
		}
	}
	return false
}

fn (mut a App) rebuild_band_entries() {
	mut list := []BandEntry{}

	std_gsm := [1, 3, 4, 7]
	mut seen_gsm := u32(0)
	for b in std_gsm {
		mask := u32(1) << u32(b)
		if (a.bs.epbse_sup[0] & mask) != 0 {
			list << BandEntry{
				rat: 0
				word: 0
				bit: b
				label: gsm_bit_label(b)
				enabled: (a.bs.epbse_cur[0] & mask) != 0
			}
			seen_gsm |= mask
		}
	}
	for b := 0; b < 32; b++ {
		mask := u32(1) << u32(b)
		if (seen_gsm & mask) == 0 && (a.bs.epbse_sup[0] & mask) != 0 {
			list << BandEntry{
				rat: 0
				word: 0
				bit: b
				label: gsm_bit_label(b)
				enabled: (a.bs.epbse_cur[0] & mask) != 0
			}
		}
	}

	for b := 0; b < 32; b++ {
		mask := u32(1) << u32(b)
		if (a.bs.epbse_sup[1] & mask) != 0 {
			list << BandEntry{
				rat: 1
				word: 1
				bit: b
				label: 'UMTS Band ${b + 1}'
				enabled: (a.bs.epbse_cur[1] & mask) != 0
			}
		}
	}

	for w := 2; w < 10; w++ {
		kind := if w == 2 {
			'FDD'
		} else if w == 3 {
			'TDD'
		} else {
			'EXT'
		}
		for b := 0; b < 32; b++ {
			mask := u32(1) << u32(b)
			if (a.bs.epbse_sup[w] & mask) != 0 {
				bnum := (w - 2) * 32 + b + 1
				list << BandEntry{
					rat: 2
					word: w
					bit: b
					label: 'LTE B${bnum:<3} (${kind})'
					enabled: (a.bs.epbse_cur[w] & mask) != 0
				}
			}
		}
	}

	for w := 0; w < a.bs.nr_sup.len; w++ {
		for b := 0; b < 32; b++ {
			mask := u32(1) << u32(b)
			if (a.bs.nr_sup[w] & mask) != 0 {
				bnum := w * 32 + b + 1
				cur_w := if w < a.bs.nr_cur.len { a.bs.nr_cur[w] } else { u32(0) }
				list << BandEntry{
					rat: 3
					word: w
					bit: b
					label: 'NR n${bnum}'
					enabled: (cur_w & mask) != 0
				}
			}
		}
	}

	a.bs.entries = list
}

fn (mut a App) load_band_select() {
	r_sup := a.modem.send('AT+EPBSE=?', 1500, false)
	r_cur := a.modem.send('AT+EPBSE?', 1500, false)
	sup, sup_cnt, sup_ok := parse_epbse_words(r_sup.lines)
	cur, cur_cnt, cur_ok := parse_epbse_words(r_cur.lines)

	a.bs.epbse_cur = cur
	if sup_ok {
		a.bs.epbse_sup = sup
		a.bs.lte_extend = sup_cnt > 5
	} else if cur_ok {
		a.bs.epbse_sup = cur
		a.bs.lte_extend = cur_cnt > 5
	}

	r_nsup := a.modem.send('AT+EPBSEH=?', 1500, false)
	r_ncur := a.modem.send('AT+EPBSEH?', 1500, false)
	nsup, nsup_ok := parse_epbseh_nr(r_nsup.lines, 0)
	ncur, ncur_ok := parse_epbseh_nr(r_ncur.lines, nsup.len)

	if nsup_ok && any_u32_nonzero(nsup) {
		a.bs.nr_sup = nsup
		a.bs.nr_words = nsup.len
		a.bs.nr_cur = if ncur_ok { ncur } else { []u32{len: nsup.len} }
		a.bs.has_nr = true
	} else if ncur_ok && any_u32_nonzero(ncur) {
		a.bs.nr_sup = ncur.clone()
		a.bs.nr_words = ncur.len
		a.bs.nr_cur = ncur
		a.bs.has_nr = true
	} else {
		a.bs.has_nr = false
		a.bs.nr_words = 0
		a.bs.nr_sup = []u32{}
		a.bs.nr_cur = []u32{}
	}

	if !a.bs.loaded {
		a.bs.epbse_orig = a.bs.epbse_cur
		a.bs.nr_orig = a.bs.nr_cur.clone()
		a.bs.loaded = true
	}

	a.rebuild_band_entries()
	a.bs.sel = 0
	a.bs.scroll = 0
	a.status_msg = 'loaded bands (lte_ext:${a.bs.lte_extend} nr:${a.bs.has_nr})'
}

fn (a App) tab_entry_indices(rat int) []int {
	mut idx := []int{}
	for i, e in a.bs.entries {
		if e.rat == rat {
			idx << i
		}
	}
	return idx
}

fn (a App) build_band_cmds() !(string, string) {
	mut g := [10]u32{}
	mut nr := []u32{len: a.bs.nr_words}

	for e in a.bs.entries {
		if !e.enabled {
			continue
		}
		mask := u32(1) << u32(e.bit)
		if e.rat == 3 {
			if e.word < nr.len {
				nr[e.word] |= mask
			}
		} else if e.word < 10 {
			g[e.word] |= mask
		}
	}

	if a.bs.epbse_cur[0] != 0 && g[0] == 0 {
		return error('forbid: keep at least 1 GSM band')
	}
	if a.bs.epbse_cur[1] != 0 && g[1] == 0 {
		return error('forbid: keep at least 1 UMTS band')
	}
	mut cur_lte := u32(0)
	mut new_lte := u32(0)
	for w := 2; w < 10; w++ {
		cur_lte |= a.bs.epbse_cur[w]
		new_lte |= g[w]
	}
	if cur_lte != 0 && new_lte == 0 {
		return error('forbid: keep at least 1 LTE band')
	}
	if a.bs.has_nr && any_u32_nonzero(a.bs.nr_cur) && !any_u32_nonzero(nr) {
		return error('forbid: keep at least 1 NR band')
	}

	if g[0] == 0 {
		g[0] = 255
	}
	if g[1] == 0 {
		g[1] = 65535
	}
	if new_lte == 0 {
		g[2] = 0xffffffff
		g[3] = 0xffffffff
	}

	mut epbse := 'AT+EPBSE=${g[0]},${g[1]},${g[2]},${g[3]}'
	if a.bs.lte_extend {
		for w := 4; w < 10; w++ {
			epbse += ',${g[w]}'
		}
	}

	mut epbseh := ''
	if a.bs.has_nr {
		mut nr_hex := strings.new_builder(nr.len * 8)
		for v in nr {
			nr_hex.write_string('${v:08x}')
		}
		epbseh = 'AT+EPBSEH="${g[0]:08x}","${g[1]:08x}","${g[2]:08x}${g[3]:08x}${g[4]:08x}","${nr_hex.str()}"'
	}

	return epbse, epbseh
}

fn (mut a App) apply_band_select() {
	epbse, epbseh := a.build_band_cmds() or {
		a.status_msg = err.msg()
		return
	}
	r1 := a.modem.send(epbse, 2500, false)
	if !r1.ok {
		a.status_msg = 'EPBSE failed (ERR/timeout)'
		return
	}
	if epbseh.len > 0 {
		r2 := a.modem.send(epbseh, 2500, false)
		if !r2.ok {
			a.status_msg = 'EPBSE OK, EPBSEH failed'
			return
		}
	}
	a.load_band_select()
	a.status_msg = 'bands applied (toggle Airplane Mode or press R to reboot modem)'
}

fn (mut a App) render_band_select(mut sb strings.Builder) {
	a.draw_chrome(mut sb, 'band select', 'tab rat  space toggle  o only  a all  d orig  y apply  R reboot  esc back')

	mut tab_line := ' '
	for t, name in band_rat_names {
		idxs := a.tab_entry_indices(t)
		mut on := 0
		for i in idxs {
			if a.bs.entries[i].enabled {
				on++
			}
		}
		lbl := '${name}(${on}/${idxs.len})'
		if t == a.bs.tab {
			tab_line += '\x1b[7m ${lbl} \x1b[0m '
		} else {
			tab_line += ' ${lbl}  '
		}
	}
	sb.write_string(tab_line + '\r\n')
	a.hr(mut sb)

	idxs := a.tab_entry_indices(a.bs.tab)
	vis := if a.rows > 11 { a.rows - 10 } else { 4 }

	if idxs.len == 0 {
		a.line(mut sb, ' \x1b[2m(no supported bands reported for ${band_rat_names[a.bs.tab]})\x1b[0m')
	} else {
		if a.bs.sel >= idxs.len {
			a.bs.sel = idxs.len - 1
		}
		if a.bs.sel < a.bs.scroll {
			a.bs.scroll = a.bs.sel
		} else if a.bs.sel >= a.bs.scroll + vis {
			a.bs.scroll = a.bs.sel - vis + 1
		}

		end := if a.bs.scroll + vis < idxs.len { a.bs.scroll + vis } else { idxs.len }
		for row := a.bs.scroll; row < end; row++ {
			e := a.bs.entries[idxs[row]]
			chk := if e.enabled { '[x]' } else { '[ ]' }
			txt := ' ${chk} ${e.label}'
			if row == a.bs.sel {
				sb.write_string(' \x1b[7m${pad_right(txt, a.cols - 2)}\x1b[0m\r\n')
			} else {
				a.line(mut sb, txt)
			}
		}
		if idxs.len > vis {
			a.line(mut sb, ' \x1b[2m... ${a.bs.sel + 1}/${idxs.len}\x1b[0m')
		}
	}

	a.hr(mut sb)
	mut cmd_err := ''
	epbse, epbseh := a.build_band_cmds() or {
		cmd_err = err.msg()
		'', ''
	}
	if cmd_err.len > 0 {
		a.line(mut sb, ' \x1b[1m! ${cmd_err}\x1b[0m')
	} else {
		a.line(mut sb, ' \x1b[2m${epbse}\x1b[0m')
		if epbseh.len > 0 {
			a.line(mut sb, ' \x1b[2m${epbseh}\x1b[0m')
		}
	}
}

fn (mut a App) handle_band_select_key(k int) {
	idxs := a.tab_entry_indices(a.bs.tab)
	match k {
		key_esc, `q` {
			a.view = .band_5g
			a.refresh_band_5g()
		}
		key_tab, key_right, `l` {
			a.bs.tab = (a.bs.tab + 1) % 4
			a.bs.sel = 0
			a.bs.scroll = 0
		}
		key_left, `h` {
			a.bs.tab = if a.bs.tab > 0 { a.bs.tab - 1 } else { 3 }
			a.bs.sel = 0
			a.bs.scroll = 0
		}
		key_up, `k` {
			if idxs.len > 0 {
				a.bs.sel = if a.bs.sel > 0 { a.bs.sel - 1 } else { idxs.len - 1 }
			}
		}
		key_down, `j` {
			if idxs.len > 0 {
				a.bs.sel = (a.bs.sel + 1) % idxs.len
			}
		}
		` ` {
			if idxs.len > 0 && a.bs.sel < idxs.len {
				ei := idxs[a.bs.sel]
				a.bs.entries[ei].enabled = !a.bs.entries[ei].enabled
			}
		}
		`o`, `O` {
			if idxs.len > 0 && a.bs.sel < idxs.len {
				target := idxs[a.bs.sel]
				for ei in idxs {
					a.bs.entries[ei].enabled = (ei == target)
				}
				a.status_msg = 'selected only ${a.bs.entries[target].label} (press y to apply)'
			}
		}
		`a`, `A` {
			for ei in idxs {
				a.bs.entries[ei].enabled = true
			}
			a.status_msg = 'all supported ${band_rat_names[a.bs.tab]} bands checked'
		}
		`d`, `D` {
			a.bs.epbse_cur = a.bs.epbse_orig
			a.bs.nr_cur = a.bs.nr_orig.clone()
			a.rebuild_band_entries()
			a.status_msg = 'restored initial masks (press y to apply)'
		}
		`y`, `Y`, key_enter {
			a.apply_band_select()
		}
		`r` {
			a.load_band_select()
		}
		`R` {
			r := a.modem.send('AT+CFUN=1,1', 2500, false)
			a.status_msg = 'AT+CFUN=1,1 -> ${ok_err(r.ok)}'
		}
		else {}
	}
}

fn (mut a App) render_log_view(mut sb strings.Builder, title string, footer string) {
	a.draw_chrome(mut sb, title, footer)
	max_lines := a.rows - 5
	start := if max_lines > 0 && a.log_lines.len > max_lines { a.log_lines.len - max_lines } else { 0 }
	for i := start; i < a.log_lines.len; i++ {
		a.line(mut sb, ' ${a.log_lines[i]}')
	}
}

fn (mut a App) render_mipi_cfg(mut sb strings.Builder) {
	a.draw_chrome(mut sb, 'mipi scan', 'left/right ports  y start  esc back')
	a.line(mut sb, ' \x1b[1mMIPI RFFE read-only bus scan\x1b[0m')
	a.hr(mut sb)
	a.line(mut sb, ' ports to scan : 0..${a.mipi_max_port}  (usid 0..15, reg 0x1E)')
	a.line(mut sb, ' sequence      : CFUN=0 -> EGCMD=53 -> scan -> CFUN=1,1')
	a.hr(mut sb)
	a.line(mut sb, ' \x1b[1mNotice:\x1b[0m enable Airplane Mode first. Data drops briefly.')
	a.line(mut sb, ' Press [y] to start scan, [esc] to cancel.')
}

fn (mut a App) render_mipi_run(mut sb strings.Builder) {
	foot := if a.mipi_done {
		if a.mipi_devs.len > 0 { 'up/down select  d dump regs  r rescan  esc menu' } else { 'r rescan  esc menu' }
	} else {
		'esc abort & reset modem'
	}
	a.draw_chrome(mut sb, 'mipi scan', foot)
	a.line(mut sb, ' ${a.mipi_progress}')
	a.hr(mut sb)
	a.line(mut sb, ' \x1b[1mPORT  USID  MAN_ID  PROD  VENDOR\x1b[0m')
	if a.mipi_devs.len == 0 {
		a.line(mut sb, ' \x1b[2m(no devices detected yet)\x1b[0m')
	} else {
		max_show := a.rows - 8
		for i, d in a.mipi_devs {
			if i >= max_show {
				break
			}
			row := '${d.port:<4}  0x${d.usid:02X}  0x${d.man_id:04X}  0x${d.reg_1d:02X}  ${d.vendor}'
			if a.mipi_done && i == a.mipi_sel {
				sb.write_string(' \x1b[7m${pad_right(row, a.cols - 2)}\x1b[0m\r\n')
			} else {
				a.line(mut sb, ' ${row}')
			}
		}
	}
}

fn (mut a App) render_mipi_dump(mut sb strings.Builder) {
	d := a.mipi_dump_dev
	foot := if a.mipi_dump_ext {
		'left/right page (${a.mipi_dump_page + 1}/8)  s std 0x00..1F  esc back'
	} else {
		'e ext dump 0x00..FF  esc back to scan'
	}
	mode_s := if a.mipi_dump_ext {
		'EXT page ${a.mipi_dump_page + 1}/8'
	} else {
		'STD 0x00..0x1F'
	}
	a.draw_chrome(mut sb, 'mipi regs', foot)
	a.line(mut sb, ' \x1b[1mport ${d.port}  usid 0x${d.usid:02X}  man 0x${d.man_id:04X} (${d.vendor})  [${mode_s}]\x1b[0m')
	a.hr(mut sb)
	a.line(mut sb, ' addr  +0 +1 +2 +3 +4 +5 +6 +7')
	page_base := if a.mipi_dump_ext { a.mipi_dump_page * 32 } else { 0 }
	for row_off := 0; row_off < 32; row_off += 8 {
		base := page_base + row_off
		mut row := ' 0x${base:02X}:'
		for off := 0; off < 8; off++ {
			idx := base + off
			if idx < a.mipi_dump_regs.len && a.mipi_dump_regs[idx] >= 0 {
				row += ' ${a.mipi_dump_regs[idx]:02X}'
			} else {
				row += ' --'
			}
		}
		a.line(mut sb, row)
	}
	a.hr(mut sb)
	a.line(mut sb, ' \x1b[2m0x1D=ProductID  0x1E=ManID[7:0]  0x1F=ManID[9:8]+USID\x1b[0m')
}

fn parse_erftx_bpi(lines []string) (u64, u64, bool) {
	for l in lines {
		if l.starts_with('+ERFTX:') {
			parts := l.all_after('+ERFTX:').trim_space().split(',')
			if parts.len >= 3 {
				d1 := strconv.parse_uint(parts[2].trim_space(), 10, 64) or { 0 }
				d2 := if parts.len >= 4 {
					strconv.parse_uint(parts[3].trim_space(), 10, 64) or { 0 }
				} else {
					u64(0)
				}
				return d1, d2, true
			}
		}
	}
	return 0, 0, false
}

fn (a App) dat_cmd() string {
	if a.tuner.dat_on {
		return 'AT+ERFIDX=0,${a.tuner.dat_idx}'
	}
	return 'AT+ERFIDX=0,-1'
}

fn (mut a App) run_bpi_read() {
	a.status_msg = 'reading BPI (CFUN=0 -> EGCMD=53 -> ERFTX=12,1,0)...'
	a.render()
	a.modem.send('AT+CFUN=0', 2500, false)
	a.modem.send('AT+EGCMD=53', 1500, false)
	r := a.modem.send('AT+ERFTX=12,1,0', 1500, false)
	d1, d2, ok := parse_erftx_bpi(r.lines)
	if ok {
		a.tuner.bpi_d1 = d1
		a.tuner.bpi_d2 = d2
		a.tuner.bpi_valid = true
	}
	a.log_lines << '> AT+ERFTX=12,1,0 -> ${ok_err(r.ok)}'
	for l in r.lines {
		a.log_lines << '  ${l}'
	}
	a.modem.send('AT+CFUN=1,1', 2500, false)
	a.status_msg = if ok {
		'BPI read OK (modem reset sent)'
	} else {
		'BPI read failed (modem reset sent)'
	}
}

fn (mut a App) render_ant_tuner(mut sb strings.Builder) {
	a.draw_chrome(mut sb, 'antenna tuner', 'up/down dat  left/right change  enter set dat  b read bpi  esc menu')
	a.line(mut sb, ' \x1b[1mDAT (Dynamic Antenna Tuning)\x1b[0m')
	dat_s := if a.tuner.dat_on { 'ENABLE' } else { 'DISABLE (-1)' }
	rows_txt := [
		' dat mode  : < ${dat_s} >',
		' dat index : < ${a.tuner.dat_idx} >  (0..15)',
	]
	for i, txt in rows_txt {
		if i == a.tuner.field {
			sb.write_string(' \x1b[7m${pad_right(txt, a.cols - 2)}\x1b[0m\r\n')
		} else {
			a.line(mut sb, txt)
		}
	}
	a.line(mut sb, ' \x1b[2mcmd: ${a.dat_cmd()}\x1b[0m')
	a.hr(mut sb)
	a.line(mut sb, ' \x1b[1mBPI Pins (read-only, offline)\x1b[0m')
	if a.tuner.bpi_valid {
		a.line(mut sb, ' BPI1 : 0x${a.tuner.bpi_d1:08X}   BPI2 : 0x${a.tuner.bpi_d2:08X}')
		mut hi := strings.new_builder(20)
		mut lo := strings.new_builder(20)
		for b := 31; b >= 16; b-- {
			hi.write_u8(if (a.tuner.bpi_d1 & (u64(1) << u64(b))) != 0 { `1` } else { `0` })
			if b % 4 == 0 && b > 16 {
				hi.write_u8(` `)
			}
		}
		for b := 15; b >= 0; b-- {
			lo.write_u8(if (a.tuner.bpi_d1 & (u64(1) << u64(b))) != 0 { `1` } else { `0` })
			if b % 4 == 0 && b > 0 {
				lo.write_u8(` `)
			}
		}
		a.line(mut sb, ' pin 31..16 : ${hi.str()}')
		a.line(mut sb, ' pin 15..0  : ${lo.str()}')
	} else {
		a.line(mut sb, ' \x1b[2mpress [b] to read BPI pins (CFUN=0 -> EGCMD=53 -> CFUN=1,1)\x1b[0m')
	}
	if a.log_lines.len > 0 {
		a.hr(mut sb)
		max_l := a.rows - 15
		start := if max_l > 0 && a.log_lines.len > max_l { a.log_lines.len - max_l } else { 0 }
		for i := start; i < a.log_lines.len; i++ {
			a.line(mut sb, ' ${a.log_lines[i]}')
		}
	}
}

fn (mut a App) handle_ant_tuner_key(k int) {
	match k {
		key_esc, `q` {
			a.view = .menu
		}
		key_up, `k`, key_down, `j` {
			a.tuner.field = 1 - a.tuner.field
		}
		key_left, `h` {
			if a.tuner.field == 0 {
				a.tuner.dat_on = !a.tuner.dat_on
			} else {
				a.tuner.dat_idx = if a.tuner.dat_idx > 0 { a.tuner.dat_idx - 1 } else { 15 }
			}
		}
		key_right, `l` {
			if a.tuner.field == 0 {
				a.tuner.dat_on = !a.tuner.dat_on
			} else {
				a.tuner.dat_idx = (a.tuner.dat_idx + 1) % 16
			}
		}
		`y`, `Y`, key_enter {
			cmd := a.dat_cmd()
			r := a.modem.send(cmd, 2000, false)
			a.log_lines << '> ${cmd} -> ${ok_err(r.ok)}'
			a.status_msg = '${cmd} -> ${ok_err(r.ok)}'
		}
		`b`, `B` {
			a.run_bpi_read()
		}
		else {}
	}
}

// RfDesenseTxTestBase$1.smali order: channel, afc, band, tsc, pcl, pattern
fn (mut a App) gsm_cmd() string {
	p := gsm_presets[a.gsm_idx]
	return 'AT+ERFTX=2,1,${p.ch},4100,${p.band},${a.gsm_tsc},${a.gsm_pcl},${a.gsm_pat}'
}

fn (mut a App) lte_cmd() string {
	p := lte_presets[a.lte_idx]
	return 'AT+ERFTX=6,0,2,${p.band},3,${p.freq},${p.is_fdd},0,0,0,1,0,${a.lte_power}'
}

fn (mut a App) nr_cmd() string {
	p := nr_presets[a.nr_idx]
	return 'AT+EGMC=1,"NrForcedTx",2,${p.band},${p.freq},${a.nr_power}'
}

fn (mut a App) render_gsm_tx(mut sb strings.Builder) {
	active := a.tx_active == .gsm
	foot := if active {
		'left/right step PCL  s/esc stop & reset'
	} else {
		'up/down field  left/right value  y start  esc back'
	}
	a.draw_chrome(mut sb, 'gsm 2g tx', foot)

	p := gsm_presets[a.gsm_idx]
	state_s := if active { '\x1b[7m TX ACTIVE \x1b[0m' } else { 'IDLE' }
	a.line(mut sb, ' state   : ${state_s}')
	a.hr(mut sb)

	pcl_note := if a.gsm_pcl == p.pcl_max { 'min pwr' } else { 'higher PCL = lower pwr' }
	rows_txt := [
		' band    : < ${p.label} >',
		' pcl     : < ${a.gsm_pcl} >  (${p.pcl_min}..${p.pcl_max}, ${pcl_note})',
		' tsc     : < ${a.gsm_tsc} >  (0..7)',
		' pattern : < ${a.gsm_pat} >  (0..6)',
	]
	for i, txt in rows_txt {
		hl := (!active && a.gsm_field == i) || (active && i == 1)
		if hl {
			sb.write_string(' \x1b[7m${pad_right(txt, a.cols - 2)}\x1b[0m\r\n')
		} else {
			a.line(mut sb, txt)
		}
	}

	a.hr(mut sb)
	a.line(mut sb, ' \x1b[2mcmd: ${a.gsm_cmd()}\x1b[0m')
	if !active {
		a.line(mut sb, ' \x1b[1mSafety:\x1b[0m Airplane Mode ON first. Press [y] to start.')
	} else {
		a.line(mut sb, ' Press [s] or [esc] to stop (AT+ERFTX=2,0) & reset.')
	}
	if a.log_lines.len > 0 {
		a.hr(mut sb)
		max_l := a.rows - 15
		start := if max_l > 0 && a.log_lines.len > max_l { a.log_lines.len - max_l } else { 0 }
		for i := start; i < a.log_lines.len; i++ {
			a.line(mut sb, ' ${a.log_lines[i]}')
		}
	}
}

fn (mut a App) render_tx(mut sb strings.Builder, is_nr bool) {
	title := if is_nr { 'nr cw tx' } else { 'lte cw tx' }
	active := (is_nr && a.tx_active == .nr) || (!is_nr && a.tx_active == .lte)
	foot := if active {
		'left/right step power  s/esc stop & reset'
	} else {
		'up/down field  left/right value  y start  esc back'
	}
	a.draw_chrome(mut sb, title, foot)

	preset := if is_nr { nr_presets[a.nr_idx] } else { lte_presets[a.lte_idx] }
	pwr := if is_nr { a.nr_power } else { a.lte_power }
	cmd := if is_nr { a.nr_cmd() } else { a.lte_cmd() }

	state_s := if active { '\x1b[7m TX ACTIVE \x1b[0m' } else { 'IDLE' }
	a.line(mut sb, ' state   : ${state_s}')
	a.hr(mut sb)

	f0 := ' band    : < ${preset.label} >'
	f1 := ' power   : < ${pwr} dBm >  (range -50..0)'
	if !active && a.tx_field == 0 {
		sb.write_string(' \x1b[7m${pad_right(f0, a.cols - 2)}\x1b[0m\r\n')
	} else {
		a.line(mut sb, f0)
	}
	if (!active && a.tx_field == 1) || active {
		sb.write_string(' \x1b[7m${pad_right(f1, a.cols - 2)}\x1b[0m\r\n')
	} else {
		a.line(mut sb, f1)
	}

	a.hr(mut sb)
	a.line(mut sb, ' \x1b[2mcmd: ${cmd}\x1b[0m')
	if !active {
		a.line(mut sb, '')
		a.line(mut sb, ' \x1b[1mSafety:\x1b[0m enable Airplane Mode first. Keep power low.')
		a.line(mut sb, ' Press [y] to run EFUN=0 + CW TX.')
	} else {
		a.line(mut sb, '')
		a.line(mut sb, ' Press [s] or [esc] to stop TX and reset modem.')
	}
	if a.log_lines.len > 0 {
		a.hr(mut sb)
		max_l := a.rows - 14
		start := if max_l > 0 && a.log_lines.len > max_l { a.log_lines.len - max_l } else { 0 }
		for i := start; i < a.log_lines.len; i++ {
			a.line(mut sb, ' ${a.log_lines[i]}')
		}
	}
}

fn (mut a App) render_digrf(mut sb strings.Builder) {
	active := a.tx_active == .digrf
	foot := if active { 's/esc stop (05) & reset' } else { 'y start (04)  esc back' }
	a.draw_chrome(mut sb, 'digrf test', foot)
	state_s := if active { '\x1b[7m RUNNING \x1b[0m' } else { 'IDLE' }
	a.line(mut sb, ' state : ${state_s}')
	a.line(mut sb, ' start : AT+EGCMD=4896,1,"04"')
	a.line(mut sb, ' stop  : AT+EGCMD=4896,1,"05"')
	a.hr(mut sb)
	for l in a.log_lines {
		a.line(mut sb, ' ${l}')
	}
}

fn (mut a App) render_console(mut sb strings.Builder) {
	urc_s := if a.con_urc { 'shown' } else { 'hidden' }
	a.draw_chrome(mut sb, 'at console', 'enter send  up/down history  tab urc:${urc_s}  esc menu')

	max_log := a.rows - 6
	start := if max_log > 0 && a.con_log.len > max_log { a.con_log.len - max_log } else { 0 }
	for i := start; i < a.con_log.len; i++ {
		a.line(mut sb, ' ${a.con_log[i]}')
	}

	prompt_row := a.rows - 2
	sb.write_string('\x1b[${prompt_row};1H')
	a.hr(mut sb)
	sb.write_string('\x1b[${a.rows - 1};1H')
	sb.write_string(clip(' at> ${a.con_input}_', a.cols))
}

fn (mut a App) render_reset(mut sb strings.Builder) {
	a.draw_chrome(mut sb, 'reset modem', 'y confirm  n/esc cancel')
	a.line(mut sb, ' \x1b[1mReset modem via AT+CFUN=1,1?\x1b[0m')
	a.hr(mut sb)
	a.line(mut sb, ' Target port : ${a.modem.port_path()}')
	a.line(mut sb, ' Cellular link restarts for ~5 seconds.')
	a.line(mut sb, '')
	a.line(mut sb, ' Press [y] to reset, [n] or [esc] to cancel.')
}

fn (mut a App) render() {
	a.update_size()
	mut sb := strings.new_builder(2048)
	match a.view {
		.preflight { a.render_preflight(mut sb) }
		.menu { a.render_menu(mut sb) }
		.rf_live { a.render_rf_live(mut sb) }
		.chlock { a.render_chlock(mut sb) }
		.antenna { a.render_antenna(mut sb) }
		.force_tx { a.render_force_tx(mut sb) }
		.band_5g { a.render_band_5g(mut sb) }
		.band_select { a.render_band_select(mut sb) }
		.rx_mimo { a.render_rx_mimo(mut sb) }
		.probe { a.render_log_view(mut sb, 'device probe', 'r refresh  esc menu') }
		.mipi_cfg { a.render_mipi_cfg(mut sb) }
		.mipi_run { a.render_mipi_run(mut sb) }
		.mipi_dump { a.render_mipi_dump(mut sb) }
		.ant_tuner { a.render_ant_tuner(mut sb) }
		.gsm_tx { a.render_gsm_tx(mut sb) }
		.lte_tx { a.render_tx(mut sb, false) }
		.nr_tx { a.render_tx(mut sb, true) }
		.digrf { a.render_digrf(mut sb) }
		.console { a.render_console(mut sb) }
		.reset_confirm { a.render_reset(mut sb) }
	}
	a.flush_frame(mut sb)
}

fn (mut a App) stop_active_tx(reset_md bool) {
	if a.tx_active == .idle {
		return
	}
	stop_cmd := match a.tx_active {
		.gsm { 'AT+ERFTX=2,0' }
		.lte { 'AT+ERFTX=6,0,0' }
		.nr { 'AT+EGMC=1,"NrForcedTx",0' }
		.digrf { 'AT+EGCMD=4896,1,"05"' }
		.idle { '' }
	}
	if stop_cmd.len > 0 {
		r := a.modem.send(stop_cmd, 2000, false)
		a.log_lines << '> ${stop_cmd} -> ${ok_err(r.ok)}'
	}
	a.tx_active = .idle
	if reset_md {
		r := a.modem.send('AT+CFUN=1,1', 2500, false)
		st := if r.ok { 'OK' } else { 'sent' }
		a.log_lines << '> AT+CFUN=1,1 -> ${st}'
	}
}

fn (mut a App) sample_rf() {
	a.rf_snap = a.modem.poll_signal(true)
	a.rf_last_poll = time.ticks()
	mut pt := -130
	mut have_pt := false
	if a.rf_snap.has_rsrp {
		pt = a.rf_snap.rsrp_dbm
		have_pt = true
	} else if a.rf_snap.has_rssi {
		pt = a.rf_snap.rssi_dbm
		have_pt = true
	} else if a.rf_snap.has_rscp {
		pt = a.rf_snap.rscp_dbm
		have_pt = true
	}
	if have_pt {
		if !a.rf_has_mm {
			a.rf_min = pt
			a.rf_max = pt
			a.rf_has_mm = true
		} else {
			if pt < a.rf_min {
				a.rf_min = pt
			}
			if pt > a.rf_max {
				a.rf_max = pt
			}
		}
	}
	a.rf_hist << pt
	if a.rf_hist.len > 48 {
		a.rf_hist.delete(0)
	}
}

fn (mut a App) refresh_chlock() {
	r := a.modem.send('AT+EMMCHLCK?', 1500, false)
	st := parse_chlock_response(r.lines)
	a.cl_state = st
	if st.enabled {
		for i, rc in chlock_rats {
			if parse_i32_def(rc[1], -1) == st.rat_code {
				a.cl_rat_i = i
				break
			}
		}
		a.cl_gsm1900 = st.gsm1900
		a.cl_arfcn = st.arfcn
		a.cl_pci = st.cell_id
		a.cl_mode_i = st.lock_mode
	}
	lbl := if st.raw.len > 0 { st.raw } else { ok_err(r.ok) }
	a.log_lines << '> AT+EMMCHLCK? -> ${lbl}'
}

fn (mut a App) refresh_antenna() {
	r := a.modem.send('AT+EGMC=0,"rx_path"', 1500, false)
	a.ant_current = if r.lines.len > 0 { r.lines[0] } else { ok_err(r.ok) }
	for l in r.lines {
		if l.starts_with('+EGMC:') {
			parts := l.all_after('+EGMC:').replace(' ', '').split(',')
			if parts.len >= 5 {
				a.ant_force = parse_i32_def(parts[1], 0) == 1
				p2 := parse_i32_def(parts[3], 3)
				p4 := parse_i32_def(parts[4], 15)
				for i, m in ant_2rx_masks {
					if m.val == p2 {
						a.ant_2rx_i = i
					}
				}
				for i, m in ant_4rx_masks {
					if m.val == p4 {
						a.ant_4rx_i = i
					}
				}
			}
		}
	}
}

fn (mut a App) refresh_band_5g() {
	a.b5_info = []string{}
	r1 := a.modem.send('AT+E5GOPT?', 1200, false)
	for l in r1.lines {
		a.b5_info << l
		if l.starts_with('+E5GOPT:') {
			val := l.all_after('+E5GOPT:').trim_space()
			for i, m in opt_5g_modes {
				if m[0] == val {
					a.b5_opt_i = i
				}
			}
		}
	}
	r2 := a.modem.send('AT+ECASW?', 1200, false)
	for l in r2.lines {
		a.b5_info << l
		if l.starts_with('+ECASW:') {
			val := l.all_after('+ECASW:').trim_space()
			a.b5_ca_on = if val == '1' { 1 } else { 0 }
		}
	}
	r_hp := a.modem.send('AT+ESBP=7,"SBP_HPUE"', 1200, false)
	for l in r_hp.lines {
		a.b5_info << l
		if l.starts_with('+ESBP:') {
			val := l.all_after('+ESBP:').trim_space()
			a.b5_hpue = if val == '1' { 1 } else { 0 }
		}
	}
	r3 := a.modem.send('AT+EPBSE?', 1200, false)
	for l in r3.lines {
		a.b5_info << l
	}
	r4 := a.modem.send('AT+EPBSEH?', 1200, false)
	for l in r4.lines {
		a.b5_info << l
	}
}

fn (mut a App) run_probe_view() {
	a.log_lines = ['probing ${a.modem.port_name()}...']
	a.view = .probe
	a.render()
	a.sup = a.modem.probe()
	a.log_lines = []string{}
	cmds := [
		'AT',
		'AT+ERXPATH?',
		'AT+EGMC=0,"rx_path"',
		'AT+EGMC=0,"nr_rx_path"',
		'AT+EGMC=0,"rx_mimo_set"',
		'AT+EMMCHLCK?',
		'AT+E5GOPT?',
		'AT+ESBP=7,"SBP_HPUE"',
		'AT+CESQ',
		'AT+CSQ',
	]
	for c in cmds {
		r := a.modem.send_retry(c, 1500, 1, false)
		st := if r.ok { 'OK' } else if r.timed_out { 'TIMEOUT' } else { 'ERR' }
		a.log_lines << '> ${c}  [${st} ${r.elapsed}ms]'
		for l in r.lines {
			a.log_lines << '  ${l}'
		}
	}
}

fn (mut a App) run_mipi_scan() {
	a.view = .mipi_run
	a.mipi_devs = []MipiDevice{}
	a.mipi_sel = 0
	a.mipi_done = false
	a.mipi_progress = 'entering non-signaling mode (CFUN=0, EGCMD=53)...'
	a.render()

	a.modem.send('AT+CFUN=0', 2500, false)
	a.modem.send('AT+EGCMD=53', 1500, false)

	mut aborted := false
	for port := 0; port <= a.mipi_max_port && !aborted; port++ {
		for usid := 0; usid <= 15; usid++ {
			a.mipi_progress = 'scanning port ${port}/${a.mipi_max_port}  usid 0x${usid:02X}...'
			a.render()

			k := C.ms_stdin_read_key(1)
			if k == key_esc || k == key_ctrl_c || k == `q` {
				aborted = true
				break
			}

			r1e := a.modem.send('AT+ERFTX=12,0,0,${port},0,${usid},30', 700, false)
			if v1e := parse_erftx_val(r1e.lines) {
				if v1e != 0 && v1e != 0xff {
					r1d := a.modem.send('AT+ERFTX=12,0,0,${port},0,${usid},29', 700, false)
					r1f := a.modem.send('AT+ERFTX=12,0,0,${port},0,${usid},31', 700, false)
					v1d := parse_erftx_val(r1d.lines) or { 0 }
					v1f := parse_erftx_val(r1f.lines) or { 0 }
					man_id := (((v1f >> 4) & 0x03) << 8) | (v1e & 0xff)
					a.mipi_devs << MipiDevice{
						port: port
						usid: usid
						reg_1d: v1d
						reg_1e: v1e
						reg_1f: v1f
						man_id: man_id
						vendor: mipi_vendor_name(man_id)
					}
					a.render()
				}
			}
		}
	}

	a.mipi_progress = if aborted {
		'aborted; resetting modem (CFUN=1,1)...'
	} else {
		'scan complete (${a.mipi_devs.len} found); resetting modem...'
	}
	a.render()
	a.modem.send('AT+CFUN=1,1', 2500, false)
	a.mipi_done = true
	a.mipi_progress = if aborted {
		'aborted (${a.mipi_devs.len} found, modem reset sent)'
	} else {
		'done (${a.mipi_devs.len} found, modem reset sent)'
	}
}

fn (mut a App) run_mipi_dump(dev MipiDevice, ext bool) {
	count := if ext { 256 } else { 32 }
	rw_type := if ext { 1 } else { 0 }
	a.mipi_dump_dev = dev
	a.mipi_dump_ext = ext
	a.mipi_dump_page = 0
	a.mipi_dump_regs = []int{len: count, init: -1}
	a.view = .mipi_dump
	a.status_msg = if ext {
		'reading EXT 0x00..0xFF (esc to abort)...'
	} else {
		'reading 0x00..0x1F (CFUN=0 -> EGCMD=53)...'
	}
	a.render()

	a.modem.send('AT+CFUN=0', 2500, false)
	a.modem.send('AT+EGCMD=53', 1500, false)
	mut aborted := false
	for reg := 0; reg < count; reg++ {
		if ext && reg % 8 == 0 {
			k := C.ms_stdin_read_key(1)
			if k == key_esc || k == key_ctrl_c || k == `q` {
				aborted = true
				break
			}
		}
		r := a.modem.send('AT+ERFTX=12,0,0,${dev.port},${rw_type},${dev.usid},${reg}', 700, false)
		if v := parse_erftx_val(r.lines) {
			a.mipi_dump_regs[reg] = v
		}
		if reg % 8 == 7 {
			if ext {
				a.mipi_dump_page = reg / 32
				a.status_msg = 'reading EXT 0x${reg:02X}/0xFF (esc to abort)...'
			}
			a.render()
		}
	}
	a.modem.send('AT+CFUN=1,1', 2500, false)
	if ext {
		a.mipi_dump_page = 0
	}
	a.status_msg = if aborted {
		'dump aborted (modem reset sent)'
	} else {
		'dump complete (modem reset sent)'
	}
}

fn (mut a App) switch_port() {
	next := (a.modem.port_idx + 1) % a.modem.ports.len
	a.modem.port_idx = next
	a.sup = a.modem.probe()
	a.status_msg = 'switched to ${a.modem.port_name()}'
}

fn (mut a App) handle_key(k int) {
	if k == key_none {
		return
	}
	a.status_msg = ''

	if k == key_ctrl_c {
		a.stop_active_tx(true)
		a.running = false
		return
	}

	match a.view {
		.preflight {
			match k {
				key_enter, ` ` { a.view = .menu }
				key_tab { a.switch_port() }
				`r` { a.sup = a.modem.probe() }
				`q`, key_esc { a.running = false }
				else {}
			}
		}
		.menu {
			match k {
				key_up, `k` {
					a.menu_idx = if a.menu_idx > 0 { a.menu_idx - 1 } else { menu_items.len - 1 }
				}
				key_down, `j` {
					a.menu_idx = (a.menu_idx + 1) % menu_items.len
				}
				key_tab {
					a.switch_port()
				}
				key_enter {
					a.log_lines = []string{}
					match a.menu_idx {
						0 {
							a.rf_paused = false
							a.rf_has_mm = false
							a.rf_hist = []int{}
							a.view = .rf_live
							a.sample_rf()
						}
						1 {
							a.cl_field = 0
							a.view = .chlock
							a.refresh_chlock()
						}
						2 {
							a.ant_field = 0
							a.view = .antenna
							a.refresh_antenna()
						}
						3 {
							a.ftx.field = 0
							a.view = .force_tx
						}
						4 {
							a.b5_field = 0
							a.view = .band_5g
							a.refresh_band_5g()
						}
						5 { a.run_probe_view() }
						6 { a.view = .mipi_cfg }
						7 {
							a.tuner.field = 0
							a.view = .ant_tuner
						}
						8 {
							a.gsm_field = 0
							a.gsm_pcl = gsm_presets[a.gsm_idx].pcl_max
							a.view = .gsm_tx
						}
						9 {
							a.tx_field = 0
							a.view = .lte_tx
						}
						10 {
							a.tx_field = 0
							a.view = .nr_tx
						}
						11 { a.view = .digrf }
						12 { a.view = .console }
						13 { a.view = .reset_confirm }
						else {}
					}
				}
				`q`, key_esc {
					a.running = false
				}
				else {}
			}
		}
		.rf_live {
			match k {
				` ` {
					a.rf_paused = !a.rf_paused
				}
				key_tab {
					a.switch_port()
					a.rf_hist = []int{}
					a.rf_has_mm = false
					a.sample_rf()
				}
				`r` {
					a.sample_rf()
				}
				key_esc, `q` {
					a.view = .menu
				}
				else {}
			}
		}
		.chlock {
			match k {
				key_esc {
					a.view = .menu
				}
				key_up {
					a.cl_field = if a.cl_field > 0 { a.cl_field - 1 } else { 4 }
				}
				key_down {
					a.cl_field = (a.cl_field + 1) % 5
				}
				key_left {
					if a.cl_field == 0 {
						a.cl_rat_i = if a.cl_rat_i > 0 { a.cl_rat_i - 1 } else { chlock_rats.len - 1 }
					} else if a.cl_field == 1 {
						a.cl_gsm1900 = 1 - a.cl_gsm1900
					} else if a.cl_field == 4 {
						a.cl_mode_i = if a.cl_mode_i > 0 { a.cl_mode_i - 1 } else { chlock_modes.len - 1 }
					}
				}
				key_right {
					if a.cl_field == 0 {
						a.cl_rat_i = (a.cl_rat_i + 1) % chlock_rats.len
					} else if a.cl_field == 1 {
						a.cl_gsm1900 = 1 - a.cl_gsm1900
					} else if a.cl_field == 4 {
						a.cl_mode_i = (a.cl_mode_i + 1) % chlock_modes.len
					}
				}
				key_backspace {
					if a.cl_field == 2 && a.cl_arfcn.len > 0 {
						a.cl_arfcn = a.cl_arfcn[..a.cl_arfcn.len - 1]
					} else if a.cl_field == 3 && a.cl_pci.len > 0 {
						a.cl_pci = a.cl_pci[..a.cl_pci.len - 1]
					}
				}
				`y`, `Y`, key_enter {
					cmd := a.chlock_cmd()
					r := a.modem.send(cmd, 2000, false)
					a.log_lines << '> ${cmd} -> ${ok_err(r.ok)}'
					for l in r.lines {
						a.log_lines << '  ${l}'
					}
					a.refresh_chlock()
				}
				`u`, `U` {
					r := a.modem.send('AT+EMMCHLCK=0', 2000, false)
					a.log_lines << '> AT+EMMCHLCK=0 -> ${ok_err(r.ok)}'
					a.refresh_chlock()
				}
				`r`, `R` {
					r := a.modem.send('AT+CFUN=1,1', 2500, false)
					st := if r.ok { 'OK' } else { 'sent' }
					a.log_lines << '> AT+CFUN=1,1 -> ${st}'
				}
				else {
					if k >= `0` && k <= `9` {
						ch := u8(k).ascii_str()
						if a.cl_field == 2 && a.cl_arfcn.len < 8 {
							a.cl_arfcn += ch
						} else if a.cl_field == 3 && a.cl_pci.len < 4 {
							a.cl_pci += ch
						}
					}
				}
			}
		}
		.antenna {
			match k {
				key_up, `k` {
					a.ant_field = if a.ant_field > 0 { a.ant_field - 1 } else { 2 }
				}
				key_down, `j` {
					a.ant_field = (a.ant_field + 1) % 3
				}
				key_left, `h` {
					if a.ant_field == 0 {
						a.ant_force = !a.ant_force
					} else if a.ant_field == 1 {
						a.ant_2rx_i = if a.ant_2rx_i > 0 { a.ant_2rx_i - 1 } else { ant_2rx_masks.len - 1 }
					} else {
						a.ant_4rx_i = if a.ant_4rx_i > 0 { a.ant_4rx_i - 1 } else { ant_4rx_masks.len - 1 }
					}
				}
				key_right, `l` {
					if a.ant_field == 0 {
						a.ant_force = !a.ant_force
					} else if a.ant_field == 1 {
						a.ant_2rx_i = (a.ant_2rx_i + 1) % ant_2rx_masks.len
					} else {
						a.ant_4rx_i = (a.ant_4rx_i + 1) % ant_4rx_masks.len
					}
				}
				key_enter {
					cmd := a.ant_cmd()
					r := a.modem.send(cmd, 2000, false)
					a.log_lines << '> ${cmd} -> ${ok_err(r.ok)}'
					a.refresh_antenna()
				}
				`r` {
					a.refresh_antenna()
				}
				key_esc, `q` {
					a.view = .menu
				}
				else {}
			}
		}
		.force_tx {
			a.handle_force_tx_key(k)
		}
		.band_5g {
			match k {
				key_up, `k` {
					a.b5_field = if a.b5_field > 0 { a.b5_field - 1 } else { 2 }
				}
				key_down, `j` {
					a.b5_field = (a.b5_field + 1) % 3
				}
				key_left, `h` {
					if a.b5_field == 0 {
						a.b5_opt_i = if a.b5_opt_i > 0 { a.b5_opt_i - 1 } else { opt_5g_modes.len - 1 }
					} else if a.b5_field == 1 {
						a.b5_ca_on = 1 - a.b5_ca_on
					} else {
						a.b5_hpue = 1 - a.b5_hpue
					}
				}
				key_right, `l` {
					if a.b5_field == 0 {
						a.b5_opt_i = (a.b5_opt_i + 1) % opt_5g_modes.len
					} else if a.b5_field == 1 {
						a.b5_ca_on = 1 - a.b5_ca_on
					} else {
						a.b5_hpue = 1 - a.b5_hpue
					}
				}
				key_enter {
					if a.b5_field == 0 {
						cmd := 'AT+E5GOPT=${opt_5g_modes[a.b5_opt_i][0]}'
						r := a.modem.send(cmd, 2000, false)
						a.status_msg = '${cmd} -> ${ok_err(r.ok)}'
					} else if a.b5_field == 1 {
						cmd := 'AT+ECASW=${a.b5_ca_on}'
						r := a.modem.send(cmd, 2000, false)
						a.status_msg = '${cmd} -> ${ok_err(r.ok)}'
					} else {
						cmd := 'AT+ESBP=5,"SBP_HPUE",${a.b5_hpue}'
						r := a.modem.send(cmd, 2000, false)
						a.status_msg = '${cmd} -> ${ok_err(r.ok)}'
					}
					a.refresh_band_5g()
				}
				`r` {
					a.refresh_band_5g()
				}
				`b`, `B` {
					a.view = .band_select
					a.load_band_select()
				}
				`m`, `M` {
					a.mimo.field = 0
					a.view = .rx_mimo
					a.refresh_rx_mimo()
				}
				key_esc, `q` {
					a.view = .menu
				}
				else {}
			}
		}
		.band_select {
			a.handle_band_select_key(k)
		}
		.rx_mimo {
			a.handle_rx_mimo_key(k)
		}
		.probe {
			match k {
				`r` { a.run_probe_view() }
				key_esc, `q` { a.view = .menu }
				else {}
			}
		}
		.mipi_cfg {
			match k {
				key_left, `h` {
					if a.mipi_max_port > 0 {
						a.mipi_max_port--
					}
				}
				key_right, `l` {
					if a.mipi_max_port < 3 {
						a.mipi_max_port++
					}
				}
				`y`, `Y` {
					a.run_mipi_scan()
				}
				key_esc, `q`, `n` {
					a.view = .menu
				}
				else {}
			}
		}
		.mipi_run {
			match k {
				key_up, `k` {
					if a.mipi_devs.len > 0 {
						a.mipi_sel = if a.mipi_sel > 0 { a.mipi_sel - 1 } else { a.mipi_devs.len - 1 }
					}
				}
				key_down, `j` {
					if a.mipi_devs.len > 0 {
						a.mipi_sel = (a.mipi_sel + 1) % a.mipi_devs.len
					}
				}
				`d`, `D` {
					if a.mipi_done && a.mipi_devs.len > 0 && a.mipi_sel < a.mipi_devs.len {
						a.run_mipi_dump(a.mipi_devs[a.mipi_sel], false)
					}
				}
				`r` {
					a.run_mipi_scan()
				}
				key_esc, `q` {
					a.view = .menu
				}
				else {}
			}
		}
		.mipi_dump {
			match k {
				key_esc, `q` {
					a.view = .mipi_run
				}
				`e`, `E` {
					if !a.mipi_dump_ext {
						a.run_mipi_dump(a.mipi_dump_dev, true)
					}
				}
				`s`, `S` {
					if a.mipi_dump_ext {
						a.run_mipi_dump(a.mipi_dump_dev, false)
					}
				}
				key_left, `h` {
					if a.mipi_dump_ext {
						a.mipi_dump_page = if a.mipi_dump_page > 0 { a.mipi_dump_page - 1 } else { 7 }
					}
				}
				key_right, `l` {
					if a.mipi_dump_ext {
						a.mipi_dump_page = (a.mipi_dump_page + 1) % 8
					}
				}
				else {}
			}
		}
		.ant_tuner {
			a.handle_ant_tuner_key(k)
		}
		.gsm_tx {
			a.handle_gsm_key(k)
		}
		.lte_tx {
			a.handle_tx_key(k, false)
		}
		.nr_tx {
			a.handle_tx_key(k, true)
		}
		.digrf {
			if a.tx_active == .digrf {
				if k == `s` || k == key_esc || k == `q` {
					a.stop_active_tx(true)
				}
			} else {
				match k {
					`y`, `Y` {
						a.log_lines = []string{}
						r0 := a.modem.send('AT+EFUN=0', 2000, false)
						a.log_lines << '> AT+EFUN=0 -> ${ok_err(r0.ok)}'
						r1 := a.modem.send('AT+EGCMD=4896,1,"04"', 2000, false)
						a.log_lines << '> AT+EGCMD=4896,1,"04" -> ${ok_err(r1.ok)}'
						for l in r1.lines {
							a.log_lines << '  ${l}'
						}
						if r1.ok {
							a.tx_active = .digrf
						}
					}
					key_esc, `q` {
						a.view = .menu
					}
					else {}
				}
			}
		}
		.console {
			match k {
				key_esc {
					a.view = .menu
				}
				key_tab {
					a.con_urc = !a.con_urc
				}
				key_backspace {
					if a.con_input.len > 0 {
						a.con_input = a.con_input[..a.con_input.len - 1]
					}
				}
				key_up {
					if a.con_hist.len > 0 && a.con_hist_i > 0 {
						a.con_hist_i--
						a.con_input = a.con_hist[a.con_hist_i]
					}
				}
				key_down {
					if a.con_hist_i < a.con_hist.len - 1 {
						a.con_hist_i++
						a.con_input = a.con_hist[a.con_hist_i]
					} else {
						a.con_hist_i = a.con_hist.len
						a.con_input = ''
					}
				}
				key_enter {
					cmd := a.con_input.trim_space()
					if cmd.len > 0 {
						a.con_hist << cmd
						a.con_hist_i = a.con_hist.len
						a.con_input = ''
						r := a.modem.send(cmd, 2500, a.con_urc)
						st := if r.ok { 'OK' } else if r.timed_out { 'TIMEOUT' } else { 'ERR' }
						a.con_log << '> ${cmd}  [${st} ${r.elapsed}ms]'
						for l in r.lines {
							a.con_log << '  ${l}'
						}
						if r.err_msg.len > 0 {
							a.con_log << '  ! ${r.err_msg}'
						}
					}
				}
				else {
					if k >= 32 && k <= 126 && a.con_input.len < 120 {
						a.con_input += u8(k).ascii_str()
					}
				}
			}
		}
		.reset_confirm {
			match k {
				`y`, `Y` {
					a.modem.send('AT+CFUN=1,1', 2500, false)
					a.modem.close()
					a.status_msg = 'modem reset sent (AT+CFUN=1,1)'
					a.view = .menu
				}
				`n`, `N`, key_esc, `q` {
					a.view = .menu
				}
				else {}
			}
		}
	}
}

fn (mut a App) handle_gsm_key(k int) {
	p := gsm_presets[a.gsm_idx]
	if a.tx_active == .gsm {
		match k {
			key_left, `-` {
				if a.gsm_pcl > p.pcl_min {
					a.gsm_pcl--
					r := a.modem.send(a.gsm_cmd(), 2000, false)
					a.log_lines << '> PCL ${a.gsm_pcl} -> ${ok_err(r.ok)}'
				}
			}
			key_right, `+` {
				if a.gsm_pcl < p.pcl_max {
					a.gsm_pcl++
					r := a.modem.send(a.gsm_cmd(), 2000, false)
					a.log_lines << '> PCL ${a.gsm_pcl} -> ${ok_err(r.ok)}'
				}
			}
			`s`, `S`, key_esc, `q` {
				a.stop_active_tx(true)
			}
			else {}
		}
		return
	}

	match k {
		key_up, `k` {
			a.gsm_field = if a.gsm_field > 0 { a.gsm_field - 1 } else { 3 }
		}
		key_down, `j` {
			a.gsm_field = (a.gsm_field + 1) % 4
		}
		key_left, `h` {
			if a.gsm_field == 0 {
				a.gsm_idx = if a.gsm_idx > 0 { a.gsm_idx - 1 } else { gsm_presets.len - 1 }
				a.gsm_pcl = gsm_presets[a.gsm_idx].pcl_max
			} else if a.gsm_field == 1 && a.gsm_pcl > p.pcl_min {
				a.gsm_pcl--
			} else if a.gsm_field == 2 && a.gsm_tsc > 0 {
				a.gsm_tsc--
			} else if a.gsm_field == 3 && a.gsm_pat > 0 {
				a.gsm_pat--
			}
		}
		key_right, `l` {
			if a.gsm_field == 0 {
				a.gsm_idx = (a.gsm_idx + 1) % gsm_presets.len
				a.gsm_pcl = gsm_presets[a.gsm_idx].pcl_max
			} else if a.gsm_field == 1 && a.gsm_pcl < p.pcl_max {
				a.gsm_pcl++
			} else if a.gsm_field == 2 && a.gsm_tsc < 7 {
				a.gsm_tsc++
			} else if a.gsm_field == 3 && a.gsm_pat < 6 {
				a.gsm_pat++
			}
		}
		`y`, `Y` {
			a.log_lines = []string{}
			r0 := a.modem.send('AT+EFUN=0', 2500, false)
			a.log_lines << '> AT+EFUN=0 -> ${ok_err(r0.ok)}'
			cmd := a.gsm_cmd()
			r1 := a.modem.send(cmd, 2500, false)
			a.log_lines << '> GSM TX -> ${ok_err(r1.ok)}'
			for l in r1.lines {
				a.log_lines << '  ${l}'
			}
			if r1.ok {
				a.tx_active = .gsm
			}
		}
		key_esc, `q` {
			a.view = .menu
		}
		else {}
	}
}

fn (mut a App) handle_tx_key(k int, is_nr bool) {
	active := (is_nr && a.tx_active == .nr) || (!is_nr && a.tx_active == .lte)
	if active {
		match k {
			key_left, `-` {
				if is_nr && a.nr_power > -50 {
					a.nr_power -= 5
					r := a.modem.send(a.nr_cmd(), 2000, false)
					a.log_lines << '> power ${a.nr_power} dBm -> ${ok_err(r.ok)}'
				} else if !is_nr && a.lte_power > -50 {
					a.lte_power -= 5
					r := a.modem.send(a.lte_cmd(), 2000, false)
					a.log_lines << '> power ${a.lte_power} dBm -> ${ok_err(r.ok)}'
				}
			}
			key_right, `+` {
				if is_nr && a.nr_power < 0 {
					a.nr_power += 5
					r := a.modem.send(a.nr_cmd(), 2000, false)
					a.log_lines << '> power ${a.nr_power} dBm -> ${ok_err(r.ok)}'
				} else if !is_nr && a.lte_power < 0 {
					a.lte_power += 5
					r := a.modem.send(a.lte_cmd(), 2000, false)
					a.log_lines << '> power ${a.lte_power} dBm -> ${ok_err(r.ok)}'
				}
			}
			`s`, `S`, key_esc, `q` {
				a.stop_active_tx(true)
			}
			else {}
		}
		return
	}

	match k {
		key_up, `k`, key_down, `j` {
			a.tx_field = 1 - a.tx_field
		}
		key_left, `h` {
			if a.tx_field == 0 {
				if is_nr {
					a.nr_idx = if a.nr_idx > 0 { a.nr_idx - 1 } else { nr_presets.len - 1 }
				} else {
					a.lte_idx = if a.lte_idx > 0 { a.lte_idx - 1 } else { lte_presets.len - 1 }
				}
			} else {
				if is_nr && a.nr_power > -50 {
					a.nr_power -= 5
				} else if !is_nr && a.lte_power > -50 {
					a.lte_power -= 5
				}
			}
		}
		key_right, `l` {
			if a.tx_field == 0 {
				if is_nr {
					a.nr_idx = (a.nr_idx + 1) % nr_presets.len
				} else {
					a.lte_idx = (a.lte_idx + 1) % lte_presets.len
				}
			} else {
				if is_nr && a.nr_power < 0 {
					a.nr_power += 5
				} else if !is_nr && a.lte_power < 0 {
					a.lte_power += 5
				}
			}
		}
		`y`, `Y` {
			a.log_lines = []string{}
			r0 := a.modem.send('AT+EFUN=0', 2500, false)
			a.log_lines << '> AT+EFUN=0 -> ${ok_err(r0.ok)}'
			cmd := if is_nr { a.nr_cmd() } else { a.lte_cmd() }
			r1 := a.modem.send(cmd, 2500, false)
			a.log_lines << '> TX -> ${ok_err(r1.ok)}'
			for l in r1.lines {
				a.log_lines << '  ${l}'
			}
			if r1.ok {
				a.tx_active = if is_nr { .nr } else { .lte }
			}
		}
		key_esc, `q` {
			a.view = .menu
		}
		else {}
	}
}

fn print_usage() {
	println('mediashit v${app_version} - MediaTek ATCI RF diagnostic TUI')
	println('')
	println('Usage:')
	println('  mediashit [options]')
	println('')
	println('Options:')
	println('  -p, --port <1|2|path>   Select ATCI device (default: /dev/radio/atci1)')
	println('      --probe             Run non-interactive device probe and exit')
	println('  -v, --version           Print version')
	println('  -h, --help              Print help')
}

fn run_cli_probe(mut m Modem) int {
	sup := m.probe()
	m.close()
	println('mediashit v${app_version} probe')
	println('uid       : ${sup.uid}')
	println('port      : ${sup.port_path} -> ${sup.real_path}')
	println('at_alive  : ${sup.at_alive}')
	println('erxpath   : ${sup.erxpath}')
	println('egmc      : ${sup.egmc_ok}')
	println('rx_path   : ${sup.rx_path}')
	println('ch_lock   : ${sup.ch_lock}')
	println('e5gopt    : ${sup.opt_5g}')
	println('cesq      : ${sup.cesq_ok}')
	println('ecell     : ${sup.ecell_ok}')
	for n in sup.notes {
		println('note      : ${n}')
	}
	return if sup.at_alive { 0 } else { 1 }
}

fn main() {
	mut app := App{}
	mut cli_probe := false

	mut i := 1
	for i < os.args.len {
		arg := os.args[i]
		match arg {
			'-h', '--help' {
				print_usage()
				return
			}
			'-v', '--version' {
				println('mediashit ${app_version}')
				return
			}
			'--probe' {
				cli_probe = true
			}
			'-p', '--port' {
				if i + 1 < os.args.len {
					i++
					val := os.args[i]
					if val == '1' {
						app.modem.port_idx = 0
					} else if val == '2' {
						app.modem.port_idx = 1
					} else {
						app.modem.ports = [val]
						app.modem.port_idx = 0
					}
				}
			}
			else {
				eprintln('mediashit: unknown option: ${arg}')
				exit(2)
			}
		}
		i++
	}

	if cli_probe {
		exit(run_cli_probe(mut app.modem))
	}

	if C.ms_term_enter_raw() != 0 {
		eprintln('mediashit: requires an interactive tty (use --probe for non-tty)')
		exit(1)
	}
	defer {
		C.ms_term_exit_raw()
	}

	app.sup = app.modem.probe()
	app.render()

	for app.running {
		k := C.ms_stdin_read_key(200)
		if k != key_none {
			app.handle_key(k)
			if app.running {
				app.render()
			}
		} else if app.view == .rf_live && !app.rf_paused {
			if time.ticks() - app.rf_last_poll >= 1000 {
				app.sample_rf()
				app.render()
			}
		}
	}

	app.stop_active_tx(false)
	app.modem.close()
}