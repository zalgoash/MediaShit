module main

import os
import strconv
import strings
import time

enum View {
	preflight
	menu
	rf_live
	diag
	rf_scan
	chlock
	net_ctrl
	antenna
	force_tx
	band_5g
	band_select
	rx_mimo
	egmc_ctrl
	ims_pdn
	sbp_sim
	pwr_misc
	tpc_ctrl
	iq_sniffer
	probe
	mipi_cfg
	mipi_run
	mipi_dump
	ant_tuner
	gsm_tx
	lte_tx
	nr_tx
	digrf
	dhl_inject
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
	pcl_min int
	pcl_max int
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

struct DiagState {
mut:
	tab    int
	scroll int
	lines  []string
	cache  [7][]string
	loaded [7]bool
}

struct DhlInjectState {
mut:
	field      int
	cat_i      int
	preset_i   int
	custom_str string = 'NL1_RX_DSP_FORCE_LOG_ON'
	arg_str    string = '0'
}

struct RfScanState {
mut:
	mode_i int
	rat_i  int
	band   string = '3'
	scroll int
	lines  []string
}

struct NetCtrlState {
mut:
	field  int
	rat_i  int = 6
	eemode int
	egtype int
	efd    int
	ecamp  int
	edrat  int
	info   []string
}

struct EgmcCtrlState {
mut:
	field  int
	key_i  int
	custom string
	args   string = '1'
}

struct ImsPdnState {
mut:
	tab    int
	field  int
	volte  int = 1
	ims_ps int = 1
	hvolte int
	roam   int
	scroll int
	lines  []string
}

struct SbpSimState {
mut:
	tab     int
	field   int
	key_i   int
	custom  string
	val_str string = '1'
	scroll  int
	lines   []string
}

struct PwrMiscState {
mut:
	field   int
	fd_mode int
	edrx    string = '0'
	slp     int
	scroll  int
	lines   []string
}

struct TpcCtrlState {
mut:
	field  int
	path   int
	pa_idx int
	rf_idx int
	gbb2   int
}

struct IqSnifferState {
mut:
	field    int
	ant_path int
	node     int
	pci      string = '0'
	crnti    string = '65535'
	tx_dump  int
}

const band_rat_names = ['GSM', 'UMTS', 'LTE', 'NR']

const diag_tabs = [
	'RF/CA',
	'EGMC',
	'Net/Reg',
	'IMS/PDN',
	'SIM/SBP',
	'Pwr/L1',
	'Syntax',
]

const ims_tabs = ['IMS/VoLTE', 'PDN/APN/URSP', 'IMS Toggles']
const sbp_tabs = ['SBP/Cfg', 'SIM/App', 'SIM-Lock']
const ant_targets = ['LTE (rx_path)', 'NR (nr_rx_path)']
const dhl_cats = ['All', 'RX/IQ', 'Sniffer', 'TPC/PWR', 'TXDFE', 'CTRL/RRM']

const dhl_presets = [
	'NL1_MT_SET_ENABLE_DISABLE',
	'NL1_NBI_FORCE_FILTER_TYPE',
	'NL1_RX_AFC_FIX_GAIN',
	'NL1_RX_DSP_FORCE_LOG_ON',
	'NL1_RX_DSP_INJECT_MSG_ID_',
	'NL1_RX_SYNC_FORCE_IDLE_N_ASYNC',
	'NL1_RX_SYNC_FORCE_CONN_N_ASYNC',
	'NL1_RX_SYNC_FORCE_NREGULAR_MODE',
	'NL1_RX_DB_FORCE_HIGH_SPEED_FLAG',
	'NL1_RX_FWS_SET_BLER_OFF_THRESHOLD',
	'NL1_RX_FWS_SET_BLER_ON_THRESHOLD',
	'NL1_RX_FWS_SET_SNR_OFF_THRESHOLD',
	'NL1_RX_FWS_SET_SNR_ON_THRESHOLD',
	'NL1_RX_FWS_SET_STATIC_FLAG_EN',
	'NL1_RX_IQ_CAPTURE_SET_MD_LOW_THRESHOLD',
	'NL1_RX_IQ_CAPTURE_SET_MD_HIGH_THRESHOLD',
	'NL1_RX_IQ_CAPTURE_SET_ONE_SHOT_FOE_LOW_THRESHOLD',
	'NL1_RX_IQ_CAPTURE_SET_ONE_SHOT_FOE_HIGH_THRESHOLD',
	'NL1_RX_IQ_CAPTURE_SET_AR_COMB_UNIF_SNR_LOW_THRESH',
	'NL1_RX_IQ_CAPTURE_SET_AR_COMB_UNIF_SNR_HIGH_THRES',
	'NL1_RX_IQ_CAPTURE_SET_PCI_LSB',
	'NL1_RX_IQ_CAPTURE_SET_PCI_MSB',
	'NL1_RX_IQ_CAPTURE_SET_AFC_MODE_LOW_THRESHOLD',
	'NL1_RX_IQ_CAPTURE_SET_AFC_MODE_HIGH_THRESHOLD',
	'NL1_RX_IQ_CAPTURE_SET_DMRS_SNR_LOW_THRESHOLD',
	'NL1_RX_IQ_CAPTURE_SET_DMRS_SNR_HIGH_THRESHOLD',
	'NL1_RX_IQ_CAPTURE_SET_RSSI_LOW_THRESHOLD',
	'NL1_RX_IQ_CAPTURE_SET_RSSI_HIGH_THRESHOLD',
	'NL1_RX_IQ_CAPTURE_SET_RSRP_LOW_THRESHOLD',
	'NL1_RX_IQ_CAPTURE_SET_RSRP_HIGH_THRESHOLD',
	'NL1_RX_IQ_CAPTURE_SET_RSSI_DIFF_LOW_THRESHOLD',
	'NL1_RX_IQ_CAPTURE_SET_RSSI_DIFF_HIGH_THRESHOLD',
	'NL1_RX_IQ_CAPTURE_SET_RSRP_DIFF_LOW_THRESHOLD',
	'NL1_RX_IQ_CAPTURE_SET_RSRP_DIFF_HIGH_THRESHOLD',
	'NL1_RX_IQ_CAPTURE_SET_SNR_DIFF_LOW_THRESHOLD',
	'NL1_RX_IQ_CAPTURE_SET_SNR_DIFF_HIGH_THRESHOLD',
	'NL1_RX_IQ_CAPTURE_SET_MAX_SSB_SNR_LOW_THRESHOLD',
	'NL1_RX_IQ_CAPTURE_SET_MAX_SSB_SNR_HIGH_THRESHOLD',
	'NL1_RX_IQ_CAPTURE_SET_MAX_TRS_SNR_LOW_THRESHOLD',
	'NL1_RX_IQ_CAPTURE_SET_MAX_TRS_SNR_HIGH_THRESHOLD',
	'NL1_RX_IQ_CAPTURE_SET_CONDITIONAL_TRIG_VALID',
	'NL1_RX_IQ_CAPTURE_SET_CONDITIONAL_STOP',
	'NL1_RX_IQ_CAPTURE_RESET',
	'NL1_RX_SNIFFER_CRNTI_LOWER_BYTE',
	'NL1_RX_SNIFFER_CRNTI_UPPER_BYTE',
	'NL1_RX_SNIFFER_CHECK_TH_NUMERATOR_LB',
	'NL1_RX_SNIFFER_CHECK_TH_NUMERATOR_UB',
	'NL1_RX_SNIFFER_CHECK_TH_DENOMINATOR_LB',
	'NL1_RX_SNIFFER_CHECK_TH_DENOMINATOR_UB',
	'NL1_TPC_FIXGAIN_PA_IDX_PATH_0',
	'NL1_TPC_FIXGAIN_PA_IDX_PATH_1',
	'NL1_TPC_FIXGAIN_PA_IDX_PATH_2',
	'NL1_TPC_FIXGAIN_RF_IDX_PATH_0',
	'NL1_TPC_FIXGAIN_RF_IDX_PATH_1',
	'NL1_TPC_FIXGAIN_RF_IDX_PATH_2',
	'NL1_TPC_FIXGAIN_GBB2_PATH_0',
	'NL1_TPC_FIXGAIN_GBB2_PATH_1',
	'NL1_TPC_FIXGAIN_GBB2_PATH_2',
	'NL1_TPC_NORMAL_INCREASE_DB_PATH_0',
	'NL1_TPC_NORMAL_INCREASE_DB_PATH_1',
	'NL1_TPC_NORMAL_INCREASE_DB_PATH_2',
	'NL1_TPC_NORMAL_DECREASE_DB_PATH_0',
	'NL1_TPC_NORMAL_DECREASE_DB_PATH_1',
	'NL1_TPC_NORMAL_DECREASE_DB_PATH_2',
	'NL1_TPC_FORCE_NORMAL_MODE',
	'NL1_TPC_FORCE_FIXGAIN_MODE',
	'NL1_TPC_FORCE_APT_MODE_PATH_0',
	'NL1_TPC_FORCE_DPD_MODE_PATH_1',
	'NL1_TPC_FORCE_ET_MODE_PATH_2',
	'NL1_TPC_CLOSE_LOOP_STATUS',
	'NL1_TPC_ENDC_DPS_STATUS',
	'NL1_TPC_TTI_BOUNDARY_AHEAD',
	'NL1_TPC_TTI_BOUNDARY_DELAY',
	'NL1_TPC_TXDFE_TTI_BOUNDARY_AHEAD_PRACH',
	'NL1_TPC_TXDFE_TTI_BOUNDARY_AHEAD_NONPRACH',
	'NL1_TPC_TXDFE_TTI_BOUNDARY_DELAY_PRACH',
	'NL1_TPC_TXDFE_TTI_BOUNDARY_DELAY_NONPRACH',
	'NL1_TPC_TIMING_15K',
	'NL1_TPC_TIMING_30K',
	'NL1_TPC_TIMING_60K',
	'NL1_TPC_TIMING_ETM_PRELOAD',
	'NL1_TPC_TIMING_ETM_TRIGGER',
	'NL1_TPC_TIMING_PA_PRELOAD',
	'NL1_TPC_TIMING_PA_TRIGGER',
	'NL1_TPC_TIMING_BPI',
	'NL1_TPC_TIMING_APC',
	'NL1_TPC_TIMING_PGA',
	'NL1_TPC_TIMING_GBB2',
	'NL1_TPC_TIMING_PGA_CFG',
	'NL1_TPC_TIMING_TXET',
	'NL1_TPC_TIMING_PMIC',
	'NL1_TXDFE_DUMP_BBL',
	'NL1_TXDFE_DUMP_RFP',
	'NL1_TXDFE_DUMP_P',
	'NL1_TXDFE_DUMP_D',
	'NL1_TXDFE_DUMP_PUSCH',
	'NL1_TXDFE_DUMP_PRACH',
	'NL1_TXDFE_DUMP_PUCCH_SRS',
	'NL1_CTRL_DL_MAX_MIMO_LAYER',
	'NL1_CTRL_UL_MAX_MIMO_LAYER',
	'NL1_CTRL_SET_AFC_SERVING_CELL',
	'NL1_CTRL_RLM_FORCE_ENABLE',
	'NL1_CTRL_TRIGGER_RA_AFTER_TA_EXPIRED_IN_VC',
	'NL1_CTRL_BM_FORCE_TRS_AR_SERV_BEAM',
	'NL1_CTRL_BM_FORCE_HST_FLAG',
	'NL1_CTRL_NRRC_FULL_BUFFER_LOG',
	'NL1_TXPWR_ADJ_DIS',
	'NL1_TXPWR_BYPASS_AMPR',
	'NL1_TXPWR_ENABLE_AMPR',
	'NL1_TXPWR_ADJ_AMPR',
	'NL1_TXPWR_FIX_PL',
	'NL1_TXPWR_FIX_PL_DIS',
	'NL1_TX_SRS_MAC_CE',
	'NL1_TX_SRS_AS_1T2R',
	'NL1_TX_CH_ARB_COVERAGE_EXTENSION_MODE',
	'NL1_RRM_PHYTEST',
	'NL1_RRM_FORCE_HST_MODE',
	'NL1_RRM_FORCE_BOP_GEAR',
	'NL1_CS_THRESHOLD',
	'NL1_CS_PHYTEST',
	'NL1_RFD_ENABLE_SA_HPUE',
	'NL1_RFD_ENABLE_NSA_HPUE',
	'NL1_RFD_HPUE_SWITCH_TO_DEFAULT',
	'NL1_RFD_SRS_AS_SCENARIO_TIMING',
	'NL1_RXDFE_SET_IQ_DUMP_ANT_PATH',
	'NL1_RXDFE_SET_IQ_DUMP_NODE',
	'NL1_RXDFE_TRIGGER_IQ_DUMP',
	'NL1_RXDFE_PCC_WA_CC_I',
	'NL1_TX_ROBUST_MODEM_MODE',
	'NL1_TX_FORCE_CDD_DISABLE',
	'NL1_TX_FORCE_CDD_ENABLE',
	'NL1_LPATH_EXTRA_ALLOC_0',
	'NL1_LPATH_EXTRA_ALLOC_1',
	'NL1_LPATH_EXTRA_ALLOC_2',
]

const egmc_keys = [
	'rx_path',
	'nr_rx_path',
	'rx_mimo_set',
	'sb_mimo_set',
	'sb_4rx_set',
	'lte_tx',
	'lte_tdd_tx_rx',
	'lte_simul_utas_swap',
	'l_utas_query',
	'n_utas_query',
	'utas_query_ant_port',
	'wcdma_utas',
	'gsm_utas',
	'c2k_utas',
	'tds_utas',
	'gsm_set_txrx_ant',
	'nr_lpwr',
	'NrRssi',
	'NrFetchTxPwr',
	'NrFetchTxRx',
	'errc_feature_get',
	'errc_feature_set',
	'nrrc_feature_get',
	'nrrc_feature_set',
	'errc_data_inactive_timer',
	'nrrc_data_inactive_timer',
	'endc_deactivation',
	'endc_cell',
	'nr_map',
	'sa_silence',
	'nwsel_search_scope',
	'bgsrch_slp_setting',
	'bgsrch_slp_delta',
	'vonr_early_conn_rel',
	'ims_early_conn_rel',
	'ims_req_hps',
	'ims_call',
	'ims_ecc_guard_timer',
	'ims_srvcc_enable',
	'non_data_sim_ignore_ps_paging',
	'stk_call_over_ims',
	'ecc_redial_notify',
	'rrc_local_release',
	'ssac_reselect',
	'delay_budget_rpt',
	'priority_band',
	'priority_band_enh',
	'max_pwr_limit',
	'sar_scenario_all',
	'sar_scenario_by_ant',
	'g5_pingpong_detection',
	'elevator_mode',
	'ant_test_to_realsim',
	'etm_set_hfp_fpwm',
	'cdma_support_query',
	'cdma_support_set',
	'query_rf_cal_chksum',
	'query_rf_cal_status',
	'ue_cap_query',
	'lte_fetch_pd_report',
	'npt_rf_scan',
	'npt_rf_scan_ds',
	'dhl_inject_string',
	'dhl_ondemand_dump',
	'boot_download_mode',
]

const sbp_cfg_keys = [
	'SBP_HPUE',
	'mtk_ct_volte_support',
	'sms_over_ip',
	'sms_over_sgs',
	'SBP_VONR',
	'SBP_NR_SA_DISABLE',
	'SBP_DISABLE_DISPLAY_ROAMING',
	'SBP_OP09_SIM_LOCK',
	'SBP_SDM_ALWAYS_CS_WHEN_2G',
	'SBP_IMS_ENABLE',
]

const erat_modes = [
	['0', 'GSM only'],
	['1', 'UMTS only'],
	['2', 'GSM + UMTS'],
	['3', 'LTE only'],
	['4', 'LTE + GSM'],
	['5', 'LTE + UMTS'],
	['6', 'LTE + UMTS + GSM'],
	['7', 'NR only'],
	['8', 'NR + LTE'],
	['10', 'NR + LTE + UMTS'],
	['11', 'NR + LTE + GSM'],
	['12', 'NR + LTE + UMTS + GSM'],
	['14', 'Auto / Full'],
]

const rf_scan_modes = [
	'Serving & Neighbor (ECELL / ENBR)',
	'CA & Bandwidth (ECAINFO / ELTEBWINFO)',
	'Band RSSI Scan (ERFSCAN)',
	'TX/RX Signal Detail (ERXRSSI / ETXPWR)',
]

const tx_dump_nodes = [
	'NL1_TXDFE_DUMP_BBL',
	'NL1_TXDFE_DUMP_RFP',
	'NL1_TXDFE_DUMP_P',
	'NL1_TXDFE_DUMP_D',
	'NL1_TXDFE_DUMP_PUSCH',
	'NL1_TXDFE_DUMP_PRACH',
	'NL1_TXDFE_DUMP_PUCCH_SRS',
]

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

const chlock_rats = [
	['LTE', '7'],
	['NR', '11'],
	['UMTS', '2'],
	['GSM', '0'],
]

const chlock_modes = [
	'Unchanged',
	'Idle only (0)',
	'Idle + Connected (3)',
]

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
	['Extended diag (7 tabs - BETA, CAN FREEZE ATCI)', 'safe'],
	['RF scan & neighbor cells', 'safe'],
	['Channel lock', 'config'],
	['RAT / Mode / FastDormancy', 'config'],
	['Antenna RX control (LTE/NR)', 'config'],
	['Force TX ant (TAS)', 'config'],
	['5G / CA / Bands / TestSIM', 'config'],
	['EGMC feature explorer', 'config'],
	['IMS / VoLTE / PDN inspector', 'safe'],
	['SBP / Cfg / SIM & Lock', 'config'],
	['Power / Thermal / L1 misc', 'safe'],
	['TPC & TX power control', 'exp'],
	['IQ capture & Sniffer setup', 'exp'],
	['Probe device', 'safe'],
	['MIPI RFFE bus scan', 'offline'],
	['Antenna tuner (BPI/DAT)', 'offline'],
	['GSM 2G TX', 'offline'],
	['LTE single-tone TX', 'offline'],
	['NR single-tone TX', 'offline'],
	['DigRF loopback', 'offline'],
	['DHL / NL1 inject helper', 'exp'],
	['Raw AT console', 'direct'],
	['Reset modem', 'offline'],
]

struct App {
mut:
	modem       Modem
	sup         DeviceSupport
	view        View = .preflight
	cols        int  = 80
	rows        int  = 24
	running     bool = true
	menu_idx    int
	menu_scroll int
	status_msg  string
	log_lines   []string

	rf_snap      SignalSnap
	rf_hist      []int
	rf_min       int
	rf_max       int
	rf_has_mm    bool
	rf_paused    bool
	rf_last_poll i64

	diag DiagState
	rfs  RfScanState
	net  NetCtrlState
	egmc EgmcCtrlState
	ims  ImsPdnState
	sbp  SbpSimState
	pwr  PwrMiscState
	tpc  TpcCtrlState
	iqs  IqSnifferState

	cl_field   int
	cl_rat_i   int
	cl_gsm1900 int
	cl_arfcn   string = '1300'
	cl_pci     string
	cl_mode_i  int
	cl_state   ChannelLockState

	ant_field   int
	ant_target  int
	ant_force   bool
	ant_2rx_i   int
	ant_4rx_i   int
	ant_current string
	ant_rssi    string
	ftx         ForceTxState
	tuner       TunerState

	b5_field   int
	b5_opt_i   int = 2
	b5_ca_on   int = 1
	b5_hpue    int
	b5_testsim int
	b5_info    []string
	bs         BandState
	mimo       RxMimoState

	mipi_max_port  int = 1
	mipi_devs      []MipiDevice
	mipi_sel       int
	mipi_progress  string
	mipi_done      bool
	mipi_dump_dev  MipiDevice
	mipi_dump_regs []int
	mipi_dump_ext  bool
	mipi_dump_page int

	tx_active  ActiveTx = .idle
	tx_field   int
	tx_thermal string
	gsm_field  int
	gsm_idx    int
	gsm_pcl    int = 19
	gsm_tsc    int
	gsm_pat    int
	lte_idx    int
	lte_power  int = -40
	nr_idx     int
	nr_power   int = -40

	dhl DhlInjectState

	con_input  string
	con_log    []string
	con_hist   []string
	con_hist_i int
	con_urc    bool
}

fn ok_err(ok bool) string {
	return if ok { 'OK' } else { 'ERR' }
}

fn cmd_status(ok bool, timed_out bool) string {
	if ok {
		return 'OK'
	}
	if timed_out {
		return 'TIMEOUT'
	}
	return 'ERR'
}

fn min_i(a int, b int) int {
	return if a < b { a } else { b }
}

fn max_i(a int, b int) int {
	return if a > b { a } else { b }
}

fn clamp_i(v int, lo int, hi int) int {
	if v < lo {
		return lo
	}
	if v > hi {
		return hi
	}
	return v
}

fn wrap_idx(cur int, delta int, count int) int {
	if count <= 0 {
		return 0
	}
	mut next := (cur + delta) % count
	if next < 0 {
		next += count
	}
	return next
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
	v := clamp_i(val, min_v, max_v)
	span := if max_v > min_v { max_v - min_v } else { 1 }
	filled := ((v - min_v) * width) / span
	return '[' + rep(`#`, filled) + rep(`-`, width - filled) + ']'
}

fn edit_text(s string, k int, max_len int, digits_only bool) string {
	if k == key_backspace {
		return if s.len > 0 { s[..s.len - 1] } else { s }
	}
	valid := if digits_only { k >= `0` && k <= `9` } else { k >= 32 && k <= 126 }
	if valid && s.len < max_len {
		return s + u8(k).ascii_str()
	}
	return s
}

fn (mut a App) export_lines(tag string, lines []string) {
	if lines.len == 0 {
		a.status_msg = 'empty'
		return
	}
	ts := time.now().unix()
	path := '/sdcard/mod_em_${tag}_${ts}.txt'
	os.write_file(path, lines.join('\n') + '\n') or {
		a.status_msg = 'save fail: ${err.msg()}'
		return
	}
	a.status_msg = 'saved ${path}'
}

fn decode_erat_name(code int) string {
	return match code {
		0 { 'GSM' }
		1 { 'UMTS' }
		2 { 'GSM+UMTS' }
		3 { 'LTE' }
		4 { 'LTE+GSM' }
		5 { 'LTE+UMTS' }
		6 { 'LTE+UMTS+GSM' }
		7 { 'NR' }
		8 { 'NR+LTE' }
		10 { 'NR+LTE+UMTS' }
		11 { 'NR+LTE+GSM' }
		12 { 'NR+LTE+UMTS+GSM' }
		14 { 'Auto' }
		else { 'RAT(${code})' }
	}
}

fn decode_reg_stat(s int) string {
	return match s {
		0 { 'Unreg' }
		1 { 'Home' }
		2 { 'Searching' }
		3 { 'Denied' }
		4 { 'Unknown' }
		5 { 'Roaming' }
		else { 'Stat(${s})' }
	}
}

fn decode_act_name(act int) string {
	return match act {
		0 { 'GSM' }
		2 { 'UTRAN' }
		3 { 'EDGE' }
		4 { 'HSDPA' }
		5 { 'HSUPA' }
		6 { 'HSPA+' }
		7 { 'LTE' }
		11, 12, 13 { 'NR' }
		else { 'AcT(${act})' }
	}
}

fn decode_lte_bw(idx int) string {
	return match idx {
		0 { '1.4 MHz' }
		1 { '3 MHz' }
		2 { '5 MHz' }
		3 { '10 MHz' }
		4 { '15 MHz' }
		5 { '20 MHz' }
		else { '${idx}' }
	}
}

fn fmt_temp_c(v int) string {
	if v > 1000 || v < -1000 {
		return '${f64(v) / 1000.0:.1f} C'
	}
	if v > 150 || v < -150 {
		return '${f64(v) / 10.0:.1f} C'
	}
	return '${v} C'
}

fn format_at_line(l string) []string {
	if l.starts_with('+ETHERMAL:') {
		p := l.all_after('+ETHERMAL:').replace(' ', '').split(',')
		if p.len >= 2 {
			t0 := parse_i32_def(p[0], 0)
			t1 := parse_i32_def(p[1], 0)
			return ['  Thermal   : zone0=${fmt_temp_c(t0)}  zone1=${fmt_temp_c(t1)}']
		}
	} else if l.starts_with('+ERXRSSI:') {
		p := l.all_after('+ERXRSSI:').replace(' ', '').split(',')
		mut segs := []string{}
		for i, v_s in p {
			v := parse_i32_def(v_s, -32768)
			segs << if v > -200 && v < 50 { 'Rx${i}=${v}dBm' } else { 'Rx${i}=n/a' }
		}
		if segs.len > 0 {
			return ['  RX RSSI   : ' + segs.join(' | ')]
		}
	} else if l.starts_with('+ETXPWR:') {
		p := l.all_after('+ETXPWR:').replace(' ', '').split(',')
		if p.len >= 2 {
			rat := parse_i32_def(p[0], -1)
			pwr := parse_i32_def(p[1], 0)
			return ['  TX Power  : ${decode_act_name(rat)}  pwr=${pwr} dBm']
		}
	} else if l.starts_with('+ERAT:') {
		p := l.all_after('+ERAT:').replace(' ', '').split(',')
		if p.len >= 1 && !p[0].starts_with('(') {
			m := parse_i32_def(p[0], -1)
			pref := if p.len >= 2 { ' pref=${decode_erat_name(parse_i32_def(p[1], -1))}' } else { '' }
			return ['  RAT Mode  : ${decode_erat_name(m)} (${m})${pref}']
		}
	} else if l.starts_with('+E5GOPT:') {
		v := l.all_after('+E5GOPT:').trim_space()
		lbl := match v {
			'1' { 'NSA only' }
			'3' { 'SA only' }
			'5' { 'SA + NSA' }
			'7' { 'Auto' }
			else { 'Mode ${v}' }
		}
		return ['  5G Option : ${lbl} (${v})']
	} else if l.starts_with('+ELTEBWINFO:') {
		p := l.all_after('+ELTEBWINFO:').replace(' ', '').split(',')
		if p.len >= 1 && !p[0].starts_with('(') {
			bw := parse_i32_def(p[0], -1)
			return ['  LTE BW    : ${decode_lte_bw(bw)} (idx=${bw})']
		}
	} else if l.starts_with('+ECAINFO:') {
		p := l.all_after('+ECAINFO:').replace(' ', '').split(',')
		if p.len >= 6 {
			pcell := decode_lte_bw(parse_i32_def(p[1], -1))
			scell := decode_lte_bw(parse_i32_def(p[3], -1))
			return ['  CA Info   : state=${p[0]} pcell_bw=${pcell} scell=${p[2]} bw=${scell} f=${p[4]},${p[5]}']
		}
	} else if l.starts_with('+ESCELLINFO:') {
		p := l.all_after('+ESCELLINFO:').replace(' ', '').split(',')
		if p.len >= 4 {
			bw := decode_lte_bw(parse_i32_def(p[3], -1))
			return ['  SCell     : arfcn=${p[0]} pci=${p[1]} band=${p[2]} bw=${bw}']
		}
	} else if l.starts_with('+EREG:') || l.starts_with('+EGREG:') || l.starts_with('+ECEREG:')
		|| l.starts_with('+ECGREG:') {
		tag := l.all_before(':')
		p := l.all_after(':').replace('"', '').replace(' ', '').split(',')
		if p.len >= 2 && !p[0].starts_with('(') {
			st := decode_reg_stat(parse_i32_def(p[1], -1))
			lac := if p.len >= 3 { ' tac/lac=0x${p[2]}' } else { '' }
			cid := if p.len >= 4 { ' cid=0x${p[3]}' } else { '' }
			act := if p.len >= 5 { ' act=${decode_act_name(parse_i32_def(p[4], -1))}' } else { '' }
			return ['  ${tag:<9} : ${st}${lac}${cid}${act}']
		}
	} else if l.starts_with('+EMDVER:') {
		p := l.all_after('+EMDVER:').trim_space().split(',')
		if p.len >= 2 {
			return ['  Baseband  : ${p[0]}', '  Build     : ${p[1]}']
		}
	} else if l.starts_with('+ECSQ:') {
		p := l.all_after('+ECSQ:').replace(' ', '').split(',')
		if p.len >= 7 && !p[0].starts_with('(') {
			return ['  ECSQ      : act=${decode_act_name(parse_i32_def(p[0], -1))} rssi=${p[1]} rscp=${p[2]} ecn0=${p[3]} rsrq=${p[4]} rsrp=${p[5]}']
		}
	} else if l.starts_with('+ECACOMB:') {
		body := l.all_after('+ECACOMB:').replace('"', '').trim_space()
		combos := body.split(';')
		if combos.len > 1 {
			mut out := []string{}
			for idx, cb in combos {
				if cb.len > 0 {
					out << '  CA#${idx + 1:<2}     : ${cb}'
				}
			}
			return out
		}
	} else if l.starts_with('+EGMC:') {
		p := l.all_after('+EGMC:').replace('"', '').trim_space().split(',')
		if p.len >= 5 && (p[0] == 'rx_path' || p[0] == 'nr_rx_path') {
			return ['  ${p[0]:<10}: force=${p[1]} 2Rx=${p[3]} 4Rx=${p[4]}']
		} else if p.len >= 7 && p[0] == 'rx_mimo_set' {
			return ['  rx_mimo   : en=${p[1]} 4x4=${p[2]} cca4x4=${p[3]} ras4x2=${p[4]} cca4x2=${p[5]} ras2x1=${p[6]}']
		} else if p.len >= 2 {
			return ['  ${p[0]:<10}: ' + p[1..].join(', ')]
		}
	} else if l.starts_with('+EPDN:') || l.starts_with('+EIF:') {
		tag := l.all_before(':')
		p := l.all_after(':').replace('"', '').trim_space().split(',')
		if p.len >= 2 {
			return ['  ${tag:<6}    : ' + p.join(' | ')]
		}
	} else if l.starts_with('+EIMSINFO:') {
		p := l.all_after('+EIMSINFO:').replace('"', '').split(',')
		if p.len >= 4 {
			return ['  IMS Info  : state=${p[0]} cid=${p[1]} rat=${p[2]} ip=${p[3]}']
		}
	}
	return ['  ${l}']
}

fn format_at_lines(cmd string, raw []string) []string {
	mut out := []string{}
	for l in raw {
		out << format_at_line(l)
	}
	if out.len == 0 && cmd.len > 0 {
		out << '  (no payload)'
	}
	return out
}

fn (mut a App) exec_batch(cmds []string, timeout_ms int, stream_diag bool) ([]string, bool) {
	mut out := []string{}
	mut aborted := false
	for c in cmds {
		k := C.ms_stdin_read_key(1)
		if k == key_esc || k == key_ctrl_c || k == `q` {
			out << '! aborted'
			aborted = true
			break
		}
		r := a.modem.send(c, timeout_ms, false)
		st := cmd_status(r.ok, r.timed_out)
		out << '> ${c}  [${st} ${r.elapsed}ms]'
		out << format_at_lines(c, r.lines)
		if stream_diag {
			a.diag.lines = out.clone()
			a.render()
		}
		if r.timed_out {
			ping := a.modem.send('AT', 1000, false)
			if ping.timed_out {
				out << '! atci hung'
				if stream_diag {
					a.diag.lines = out.clone()
				}
				aborted = true
				break
			}
		}
	}
	return out, aborted
}

fn (mut a App) log_send(cmd string, timeout_ms int) {
	r := a.modem.send(cmd, timeout_ms, false)
	st := cmd_status(r.ok, r.timed_out)
	a.log_lines << '> ${cmd} -> ${st} (${r.elapsed}ms)'
	a.log_lines << format_at_lines(cmd, r.lines)
	a.status_msg = '${cmd} -> ${st}'
}

fn (mut a App) update_size() {
	mut c := 80
	mut r := 24
	C.ms_term_size(&c, &r)
	a.cols = max_i(38, c)
	a.rows = max_i(15, r)
}

fn (mut a App) flush_frame(mut sb strings.Builder) {
	out := sb.str()
	C.ms_stdout_write(out.str, out.len)
}

fn (mut a App) draw_chrome(mut sb strings.Builder, subtitle string, footer string) {
	sb.write_string('\x1b[2J\x1b[H\x1b[0m')
	right := '[${a.modem.port_name()}]'
	left := if subtitle.len > 0 { ' mod_em / ${subtitle}' } else { ' mod_em v${app_version}' }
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

fn (mut a App) draw_field(mut sb strings.Builder, txt string, active bool) {
	if active {
		sb.write_string(' \x1b[7m${pad_right(txt, a.cols - 2)}\x1b[0m\r\n')
	} else {
		a.line(mut sb, txt)
	}
}

fn (mut a App) draw_fields(mut sb strings.Builder, rows []string, active_idx int) {
	for i, txt in rows {
		a.draw_field(mut sb, txt, i == active_idx)
	}
}

fn (mut a App) draw_tabs(mut sb strings.Builder, tabs []string, active int) {
	mut tl := ' '
	for i, t in tabs {
		tl += if i == active { '\x1b[7m ${t} \x1b[0m ' } else { ' ${t}  ' }
	}
	sb.write_string(tl + '\r\n')
}

fn (mut a App) draw_scroll_lines(mut sb strings.Builder, lines []string, scroll int, top_used int) int {
	vis := max_i(4, a.rows - top_used)
	max_scr := max_i(0, lines.len - vis)
	scr := clamp_i(scroll, 0, max_scr)
	end := min_i(scr + vis, lines.len)
	for i := scr; i < end; i++ {
		a.line(mut sb, ' ${lines[i]}')
	}
	if lines.len > vis {
		a.line(mut sb, ' \x1b[2m... ${scr + 1}-${end}/${lines.len}\x1b[0m')
	}
	return scr
}

fn (mut a App) draw_tail_log(mut sb strings.Builder, lines []string, top_used int, with_hr bool) {
	if lines.len == 0 {
		return
	}
	if with_hr {
		a.hr(mut sb)
	}
	max_l := a.rows - top_used
	start := if max_l > 0 && lines.len > max_l { lines.len - max_l } else { 0 }
	for i := start; i < lines.len; i++ {
		a.line(mut sb, ' ${lines[i]}')
	}
}

fn (a App) scroll_max(total int, top_used int) int {
	vis := max_i(4, a.rows - top_used)
	return max_i(0, total - vis)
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

fn (mut a App) handle_preflight_key(k int) {
	match k {
		key_enter, ` ` { a.view = .menu }
		key_tab { a.switch_port() }
		`r` { a.sup = a.modem.probe() }
		`q`, key_esc { a.running = false }
		else {}
	}
}

fn (mut a App) render_menu(mut sb strings.Builder) {
	a.draw_chrome(mut sb, '', 'up/down move  enter open  tab port  q quit')
	egmc := if a.sup.egmc_ok { 'yes' } else { 'no' }
	g5 := if a.sup.opt_5g.len > 0 { a.sup.opt_5g } else { '-' }
	alive := if a.sup.at_alive { 'ok' } else { 'err' }
	sb.write_string(' \x1b[2mat:${alive}  egmc:${egmc}  5g:${g5}  dev:${a.sup.real_path}\x1b[0m\r\n')
	a.hr(mut sb)

	vis := max_i(4, a.rows - 6)
	if a.menu_idx < a.menu_scroll {
		a.menu_scroll = a.menu_idx
	} else if a.menu_idx >= a.menu_scroll + vis {
		a.menu_scroll = a.menu_idx - vis + 1
	}
	a.menu_scroll = clamp_i(a.menu_scroll, 0, max_i(0, menu_items.len - vis))
	end := min_i(a.menu_scroll + vis, menu_items.len)

	inner_w := if a.cols > 4 { a.cols - 4 } else { a.cols }
	for i := a.menu_scroll; i < end; i++ {
		item := menu_items[i]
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
	if menu_items.len > vis {
		a.line(mut sb, ' \x1b[2m... ${a.menu_idx + 1}/${menu_items.len}\x1b[0m')
	}
}

fn (mut a App) open_menu_item() {
	a.log_lines = []string{}
	match a.menu_idx {
		0 {
			a.rf_paused = false
			a.rf_has_mm = false
			a.rf_hist = []int{}
			a.view = .rf_live
			a.sample_rf()
		}
		1 { a.run_diag_tab(0, false) }
		2 {
			a.view = .rf_scan
			a.run_rf_scan(0)
		}
		3 {
			a.cl_field = 0
			a.view = .chlock
			a.refresh_chlock()
		}
		4 {
			a.net.field = 0
			a.view = .net_ctrl
			a.refresh_net_ctrl()
		}
		5 {
			a.ant_field = 0
			a.view = .antenna
			a.refresh_antenna()
		}
		6 {
			a.ftx.field = 0
			a.view = .force_tx
		}
		7 {
			a.b5_field = 0
			a.view = .band_5g
			a.refresh_band_5g()
		}
		8 {
			a.egmc.field = 0
			a.view = .egmc_ctrl
		}
		9 {
			a.view = .ims_pdn
			a.load_ims_pdn(0)
		}
		10 {
			a.sbp.field = 0
			a.view = .sbp_sim
			a.load_sbp_sim(0)
		}
		11 {
			a.pwr.field = 0
			a.view = .pwr_misc
			a.refresh_pwr_misc()
		}
		12 {
			a.tpc.field = 0
			a.view = .tpc_ctrl
		}
		13 {
			a.iqs.field = 0
			a.view = .iq_sniffer
		}
		14 { a.run_probe_view() }
		15 { a.view = .mipi_cfg }
		16 {
			a.tuner.field = 0
			a.view = .ant_tuner
		}
		17 {
			a.gsm_field = 0
			a.gsm_pcl = gsm_presets[a.gsm_idx].pcl_max
			a.view = .gsm_tx
			a.poll_thermal()
		}
		18 {
			a.tx_field = 0
			a.view = .lte_tx
			a.poll_thermal()
		}
		19 {
			a.tx_field = 0
			a.view = .nr_tx
			a.poll_thermal()
		}
		20 { a.view = .digrf }
		21 {
			a.dhl.field = 0
			a.view = .dhl_inject
		}
		22 { a.view = .console }
		23 { a.view = .reset_confirm }
		else {}
	}
}

fn (mut a App) handle_menu_key(k int) {
	match k {
		key_up, `k` { a.menu_idx = wrap_idx(a.menu_idx, -1, menu_items.len) }
		key_down, `j` { a.menu_idx = wrap_idx(a.menu_idx, 1, menu_items.len) }
		key_tab { a.switch_port() }
		key_enter { a.open_menu_item() }
		`q`, key_esc { a.running = false }
		else {}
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
	} else if a.rf_snap.has_rscp {
		b := meter_bar(a.rf_snap.rscp_dbm, -120, -45, bar_w)
		a.line(mut sb, ' RSCP  ${a.rf_snap.rscp_dbm:4} dBm  ${b}')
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
	plot_w := if a.cols > 14 { min_i(a.cols - 10, 36) } else { 12 }
	levels := [-65, -85, -105, -125]
	start := max_i(0, a.rf_hist.len - plot_w)
	pad_left := plot_w - (a.rf_hist.len - start)
	for lvl in levels {
		mut row := strings.new_builder(plot_w)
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
		a.line(mut sb, ' \x1b[2mECELL unavailable\x1b[0m')
	} else if a.rf_snap.cells.len > 0 {
		limit := max_i(2, a.rows - 16)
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

fn (mut a App) handle_rf_live_key(k int) {
	match k {
		` ` { a.rf_paused = !a.rf_paused }
		key_tab {
			a.switch_port()
			a.rf_hist = []int{}
			a.rf_has_mm = false
			a.sample_rf()
		}
		`r` { a.sample_rf() }
		key_esc, `q` { a.view = .menu }
		else {}
	}
}

fn diag_cmds_for_tab(tab int) []string {
	return match tab {
		0 {
			[
				'AT+EMDVER?',
				'AT+ERAT?',
				'AT+EPSCONFIG?',
				'AT+ECSQ',
				'AT+ERXRSSI?',
				'AT+ETXPWR?',
				'AT+ETHERMAL?',
				'AT+ECAINFO?',
				'AT+ELTEBWINFO?',
				'AT+ESCELLINFO?',
				'AT+ECELLINFO?',
				'AT+ECACOMB?',
				'AT+ENRCABAND?',
				'AT+EMAXPWR?',
				'AT+EPHYCONFIG?',
				'AT+ERXPATH?',
				'AT+EREJINFO?',
				'AT+ECCAUSE?',
			]
		}
		1 {
			[
				'AT+EGMC=0,"query_rf_cal_chksum"',
				'AT+EGMC=0,"query_rf_cal_status"',
				'AT+EGMC=0,"rx_path"',
				'AT+EGMC=0,"nr_rx_path"',
				'AT+EGMC=0,"rx_mimo_set"',
				'AT+EGMC=0,"utas_query_ant_port"',
				'AT+EGMC=0,"l_utas_query"',
				'AT+EGMC=0,"n_utas_query"',
				'AT+EGMC=0,"wcdma_utas"',
				'AT+EGMC=0,"gsm_utas"',
				'AT+EGMC=0,"errc_feature_get"',
				'AT+EGMC=0,"nrrc_feature_get"',
				'AT+EGMC=0,"NrRssi"',
			]
		}
		2 {
			[
				'AT+EREG?',
				'AT+EGREG?',
				'AT+ECEREG?',
				'AT+ECGREG?',
				'AT+EOPS?',
				'AT+ENW?',
				'AT+ENWINFO?',
				'AT+EEMODE?',
				'AT+EGTYPE?',
				'AT+EMCSS?',
				'AT+EDMODE?',
				'AT+ERCR?',
				'AT+ESCG?',
				'AT+ENBR?',
				'AT+EEUTRACELLS?',
			]
		}
		3 {
			[
				'AT+EIMSINFO?',
				'AT+EIMSESS?',
				'AT+EIMSVCAP?',
				'AT+EIMSTCAP?',
				'AT+EIMSVOLTE?',
				'AT+EIMSPS?',
				'AT+EIMSCONS?',
				'AT+EIMSROAM?',
				'AT+EHVOLTE?',
				'AT+EWFC?',
				'AT+EWFCRVOUT?',
				'AT+EWIFIMAC?',
				'AT+EPDN?',
				'AT+EGDCONT?',
				'AT+EIF?',
			]
		}
		4 {
			[
				'AT+ESIMS?',
				'AT+ESIMINFO?',
				'AT+ESIMAPP?',
				'AT+ESIMEXIST?',
				'AT+EUSIM?',
				'AT+EPIN?',
				'AT+EPINC?',
				'AT+ETESTSIM?',
				'AT+EVSIM?',
				'AT+ESMLCK?',
				'AT+ECELCK?',
				'AT+ESBP?',
				'AT+EDSBP?',
				'AT+ESBPID?',
				'AT+EGMR=0,7',
				'AT+ECFGGET="mtk_ct_volte_support"',
				'AT+ECFGGET="sms_over_ip"',
				'AT+ECFGGET="sms_over_sgs"',
			]
		}
		5 {
			[
				'AT+ELCE?',
				'AT+EXLCE?',
				'AT+EUEDRX?',
				'AT+EFD?',
				'AT+EPWM?',
				'AT+ELATENCY?',
				'AT+EMOBD?',
				'AT+EMODCFG?',
				'AT+EDRBSTATE?',
				'AT+EMSLU?',
				'AT+EIND?',
				'AT+EINFO?',
				'AT+EMDTIMETICK?',
			]
		}
		else {
			[
				'AT+ERAT=?',
				'AT+ERFTX=?',
				'AT+ERFSCAN=?',
				'AT+EPHYCONFIG=?',
				'AT+EDMFAPP=?',
				'AT+EMAXPWR=?',
				'AT+ENRCABAND=?',
				'AT+ETESTSIM=?',
				'AT+EDFT=?',
				'AT+EPWM=?',
				'AT+EMMCHLCK=?',
				'AT+ESMLCK=?',
				'AT+ECACOMB=?',
				'AT+EGDCONT=?',
				'AT+EUEDRX=?',
				'AT+EFD=?',
				'AT+EEMODE=?',
				'AT+EGTYPE=?',
			]
		}
	}
}

fn (mut a App) run_diag_tab(tab int, force bool) {
	a.diag.tab = tab
	a.diag.scroll = 0
	a.view = .diag
	if !force && a.diag.loaded[tab] {
		a.diag.lines = a.diag.cache[tab].clone()
		return
	}
	a.diag.lines = ['polling ${diag_tabs[tab]}...']
	a.render()
	out, aborted := a.exec_batch(diag_cmds_for_tab(tab), 1500, true)
	a.diag.lines = out
	if !aborted {
		a.diag.cache[tab] = out.clone()
		a.diag.loaded[tab] = true
	}
}

fn (mut a App) render_diag(mut sb strings.Builder) {
	a.draw_chrome(mut sb, 'extended diag', 'tab/lr switch  up/down scroll  r refresh  w save  esc menu')
	a.draw_tabs(mut sb, diag_tabs, a.diag.tab)
	a.hr(mut sb)
	a.diag.scroll = a.draw_scroll_lines(mut sb, a.diag.lines, a.diag.scroll, 7)
}

fn (mut a App) handle_diag_key(k int) {
	max_scr := a.scroll_max(a.diag.lines.len, 7)
	match k {
		key_esc, `q` { a.view = .menu }
		key_tab, key_right, `l` { a.run_diag_tab(wrap_idx(a.diag.tab, 1, diag_tabs.len), false) }
		key_left, `h` { a.run_diag_tab(wrap_idx(a.diag.tab, -1, diag_tabs.len), false) }
		key_up, `k` { a.diag.scroll = max_i(0, a.diag.scroll - 1) }
		key_down, `j` { a.diag.scroll = min_i(max_scr, a.diag.scroll + 1) }
		`r` { a.run_diag_tab(a.diag.tab, true) }
		`w`, `W` { a.export_lines('diag_t${a.diag.tab}', a.diag.lines) }
		else {}
	}
}

fn (a App) rf_scan_cmds(mode int) []string {
	return match mode {
		0 { ['AT+ECELL', 'AT+ENBR?', 'AT+ECELLINFO?', 'AT+EEUTRACELLS?', 'AT+EBCELL?'] }
		1 { ['AT+ECAINFO?', 'AT+ELTEBWINFO?', 'AT+ESCELLINFO?', 'AT+ECACOMB?', 'AT+ENRCABAND?'] }
		2 {
			rat_code := chlock_rats[a.rfs.rat_i][1]
			b := if a.rfs.band.len > 0 { a.rfs.band } else { '3' }
			['AT+ERFSCAN=?', 'AT+ERFSCAN=${rat_code},${b}', 'AT+ERFPD?']
		}
		else { ['AT+ERXRSSI?', 'AT+ETXPWR?', 'AT+ECSQ', 'AT+EGMC=0,"NrRssi"'] }
	}
}

fn (mut a App) run_rf_scan(mode int) {
	a.rfs.mode_i = mode
	a.rfs.scroll = 0
	a.rfs.lines = ['running ${rf_scan_modes[mode]}...']
	a.render()
	out, _ := a.exec_batch(a.rf_scan_cmds(mode), 2000, false)
	a.rfs.lines = out
}

fn (mut a App) render_rf_scan(mut sb strings.Builder) {
	a.draw_chrome(mut sb, 'rf scan & cells', 'lr mode  1-4 jump  r run  w save  esc menu')
	a.line(mut sb, ' mode : < ${rf_scan_modes[a.rfs.mode_i]} >')
	if a.rfs.mode_i == 2 {
		a.line(mut sb, ' scan : rat=${chlock_rats[a.rfs.rat_i][0]}  band=${a.rfs.band}_  (space rat, 0-9 band)')
	}
	a.hr(mut sb)
	top_used := if a.rfs.mode_i == 2 { 9 } else { 8 }
	a.rfs.scroll = a.draw_scroll_lines(mut sb, a.rfs.lines, a.rfs.scroll, top_used)
}

fn (mut a App) handle_rf_scan_key(k int) {
	top_used := if a.rfs.mode_i == 2 { 9 } else { 8 }
	max_scr := a.scroll_max(a.rfs.lines.len, top_used)
	match k {
		key_esc, `q` { a.view = .menu }
		key_left, `h` { a.run_rf_scan(wrap_idx(a.rfs.mode_i, -1, rf_scan_modes.len)) }
		key_right, `l`, key_tab { a.run_rf_scan(wrap_idx(a.rfs.mode_i, 1, rf_scan_modes.len)) }
		key_up, `k` { a.rfs.scroll = max_i(0, a.rfs.scroll - 1) }
		key_down, `j` { a.rfs.scroll = min_i(max_scr, a.rfs.scroll + 1) }
		` ` {
			if a.rfs.mode_i == 2 {
				a.rfs.rat_i = wrap_idx(a.rfs.rat_i, 1, chlock_rats.len)
			}
		}
		`r`, key_enter { a.run_rf_scan(a.rfs.mode_i) }
		`w`, `W` { a.export_lines('rf_scan', a.rfs.lines) }
		else {
			if a.rfs.mode_i == 2 && (k == key_backspace || (k >= `0` && k <= `9`)) {
				a.rfs.band = edit_text(a.rfs.band, k, 4, true)
			} else if k >= `1` && k <= `4` {
				a.run_rf_scan(k - int(`1`))
			}
		}
	}
}

fn (mut a App) refresh_net_ctrl() {
	a.net.info = []string{}
	for c in ['AT+ERAT?', 'AT+EEMODE?', 'AT+EGTYPE?', 'AT+EFD?', 'AT+ECAMP?', 'AT+EDRAT?'] {
		r := a.modem.send(c, 1000, false)
		a.net.info << r.lines
	}
}

fn (a App) net_ctrl_cmd() string {
	return match a.net.field {
		0 { 'AT+ERAT=${erat_modes[a.net.rat_i][0]}' }
		1 { 'AT+EEMODE=${a.net.eemode}' }
		2 { 'AT+EGTYPE=${a.net.egtype}' }
		3 { 'AT+EFD=${a.net.efd}' }
		4 { 'AT+ECAMP=${a.net.ecamp}' }
		else { 'AT+EDRAT=${a.net.edrat}' }
	}
}

fn (mut a App) render_net_ctrl(mut sb strings.Builder) {
	a.draw_chrome(mut sb, 'rat & mode ctrl', 'up/down field  lr value  y/enter apply  r refresh  esc menu')
	rows := [
		' RAT mode (ERAT)     : < ${erat_modes[a.net.rat_i][0]} (${erat_modes[a.net.rat_i][1]}) >',
		' UE op mode (EEMODE) : < ${a.net.eemode} >  (0..4)',
		' GPRS attach(EGTYPE) : < ${a.net.egtype} >  (0..4)',
		' Fast Dormancy (EFD) : < ${a.net.efd} >  (0..3)',
		' Camp control(ECAMP) : < ${a.net.ecamp} >  (0/1)',
		' Dual RAT (EDRAT)    : < ${a.net.edrat} >  (0/1)',
	]
	a.draw_fields(mut sb, rows, a.net.field)
	a.hr(mut sb)
	a.line(mut sb, ' \x1b[2mcmd: ${a.net_ctrl_cmd()}\x1b[0m')
	a.hr(mut sb)
	limit := max_i(3, a.rows - 14)
	for i, l in a.net.info {
		if i >= limit {
			break
		}
		a.line(mut sb, ' ${l}')
	}
}

fn (mut a App) handle_net_ctrl_key(k int) {
	match k {
		key_esc, `q` { a.view = .menu }
		key_up, `k` { a.net.field = wrap_idx(a.net.field, -1, 6) }
		key_down, `j` { a.net.field = wrap_idx(a.net.field, 1, 6) }
		key_left, `h`, key_right, `l` {
			d := if k == key_left || k == `h` { -1 } else { 1 }
			match a.net.field {
				0 { a.net.rat_i = wrap_idx(a.net.rat_i, d, erat_modes.len) }
				1 { a.net.eemode = wrap_idx(a.net.eemode, d, 5) }
				2 { a.net.egtype = wrap_idx(a.net.egtype, d, 5) }
				3 { a.net.efd = wrap_idx(a.net.efd, d, 4) }
				4 { a.net.ecamp = 1 - a.net.ecamp }
				else { a.net.edrat = 1 - a.net.edrat }
			}
		}
		`y`, `Y`, key_enter {
			cmd := a.net_ctrl_cmd()
			r := a.modem.send(cmd, 2000, false)
			a.status_msg = '${cmd} -> ${ok_err(r.ok)}'
			a.refresh_net_ctrl()
		}
		`r` { a.refresh_net_ctrl() }
		else {}
	}
}

fn (a App) egmc_active_key() string {
	return if a.egmc.custom.len > 0 { a.egmc.custom } else { egmc_keys[a.egmc.key_i] }
}

fn (mut a App) render_egmc_ctrl(mut sb strings.Builder) {
	a.draw_chrome(mut sb, 'egmc explorer', 'up/down field  lr key  enter query  ] set  w save  esc menu')
	a.line(mut sb, ' \x1b[1mAT+EGMC Feature Explorer\x1b[0m (${a.egmc.key_i + 1}/${egmc_keys.len})')
	a.hr(mut sb)
	rows := [
		' key preset : < ${egmc_keys[a.egmc.key_i]} >',
		' custom key : ${a.egmc.custom}_  (blank=preset)',
		' set args   : ${a.egmc.args}_',
	]
	a.draw_fields(mut sb, rows, a.egmc.field)
	kname := a.egmc_active_key()
	a.hr(mut sb)
	a.line(mut sb, ' \x1b[2m[enter] AT+EGMC=0,"${kname}"   []] AT+EGMC=1,"${kname}",${a.egmc.args}\x1b[0m')
	a.draw_tail_log(mut sb, a.log_lines, 13, true)
}

fn (mut a App) handle_egmc_ctrl_key(k int) {
	match k {
		key_esc {
			a.view = .menu
			return
		}
		key_up {
			a.egmc.field = wrap_idx(a.egmc.field, -1, 3)
			return
		}
		key_down {
			a.egmc.field = wrap_idx(a.egmc.field, 1, 3)
			return
		}
		key_enter {
			a.log_send('AT+EGMC=0,"${a.egmc_active_key()}"', 1500)
			return
		}
		`]` {
			kname := a.egmc_active_key()
			cmd := if a.egmc.args.len > 0 {
				'AT+EGMC=1,"${kname}",${a.egmc.args}'
			} else {
				'AT+EGMC=1,"${kname}"'
			}
			a.log_send(cmd, 2000)
			return
		}
		else {}
	}
	if a.egmc.field == 1 {
		a.egmc.custom = edit_text(a.egmc.custom, k, 48, false)
		return
	}
	if a.egmc.field == 2 {
		a.egmc.args = edit_text(a.egmc.args, k, 36, false)
		return
	}
	match k {
		key_left { a.egmc.key_i = wrap_idx(a.egmc.key_i, -1, egmc_keys.len) }
		key_right { a.egmc.key_i = wrap_idx(a.egmc.key_i, 1, egmc_keys.len) }
		`w`, `W` { a.export_lines('egmc', a.log_lines) }
		`q` { a.view = .menu }
		else {}
	}
}

fn (mut a App) load_ims_pdn(tab int) {
	a.ims.tab = tab
	a.ims.scroll = 0
	a.ims.lines = ['loading...']
	a.render()
	cmds := match tab {
		0 {
			[
				'AT+EIMSINFO?',
				'AT+EIMSESS?',
				'AT+EIMSVCAP?',
				'AT+EIMSTCAP?',
				'AT+EIMSVOLTE?',
				'AT+EIMSPS?',
				'AT+EHVOLTE?',
				'AT+EIMSROAM?',
				'AT+EWFC?',
				'AT+EWIFIMAC?',
			]
		}
		1 { ['AT+EPDN?', 'AT+EGDCONT?', 'AT+EIF?'] }
		else { ['AT+EIMSVOLTE?', 'AT+EIMSPS?', 'AT+EHVOLTE?', 'AT+EIMSROAM?'] }
	}
	out, _ := a.exec_batch(cmds, 1500, false)
	a.ims.lines = out
}

fn (a App) ims_toggle_cmd() string {
	return match a.ims.field {
		0 { 'AT+EIMSVOLTE=${a.ims.volte}' }
		1 { 'AT+EIMSPS=${a.ims.ims_ps}' }
		2 { 'AT+EHVOLTE=${a.ims.hvolte}' }
		else { 'AT+EIMSROAM=${a.ims.roam}' }
	}
}

fn (mut a App) render_ims_pdn(mut sb strings.Builder) {
	a.draw_chrome(mut sb, 'ims / pdn', 'tab/lr switch  up/down scroll/field  r refresh  w save  esc menu')
	a.draw_tabs(mut sb, ims_tabs, a.ims.tab)
	a.hr(mut sb)
	if a.ims.tab == 2 {
		rows := [
			' VoLTE (EIMSVOLTE) : < ${a.ims.volte} >',
			' IMS PS (EIMSPS)   : < ${a.ims.ims_ps} >',
			' hVoLTE (EHVOLTE)  : < ${a.ims.hvolte} >  (0..4)',
			' IMS Roam          : < ${a.ims.roam} >',
		]
		a.draw_fields(mut sb, rows, a.ims.field)
		a.hr(mut sb)
		a.line(mut sb, ' \x1b[2m[enter] ${a.ims_toggle_cmd()}   (space toggles)\x1b[0m')
		return
	}
	a.ims.scroll = a.draw_scroll_lines(mut sb, a.ims.lines, a.ims.scroll, 7)
}

fn (mut a App) handle_ims_pdn_key(k int) {
	max_scr := a.scroll_max(a.ims.lines.len, 7)
	match k {
		key_esc, `q` { a.view = .menu }
		key_tab { a.load_ims_pdn(wrap_idx(a.ims.tab, 1, 3)) }
		key_left, `h`, key_right, `l`, ` ` {
			is_prev := k == key_left || k == `h`
			if a.ims.tab == 2 {
				d := if is_prev { -1 } else { 1 }
				match a.ims.field {
					0 { a.ims.volte = 1 - a.ims.volte }
					1 { a.ims.ims_ps = 1 - a.ims.ims_ps }
					2 { a.ims.hvolte = wrap_idx(a.ims.hvolte, d, 5) }
					else { a.ims.roam = 1 - a.ims.roam }
				}
			} else if k != ` ` {
				a.load_ims_pdn(wrap_idx(a.ims.tab, if is_prev { -1 } else { 1 }, 3))
			}
		}
		key_up, `k` {
			if a.ims.tab == 2 {
				a.ims.field = wrap_idx(a.ims.field, -1, 4)
			} else {
				a.ims.scroll = max_i(0, a.ims.scroll - 1)
			}
		}
		key_down, `j` {
			if a.ims.tab == 2 {
				a.ims.field = wrap_idx(a.ims.field, 1, 4)
			} else {
				a.ims.scroll = min_i(max_scr, a.ims.scroll + 1)
			}
		}
		key_enter, `y` {
			if a.ims.tab == 2 {
				cmd := a.ims_toggle_cmd()
				r := a.modem.send(cmd, 1500, false)
				a.status_msg = '${cmd} -> ${ok_err(r.ok)}'
			}
		}
		`r` { a.load_ims_pdn(a.ims.tab) }
		`w`, `W` { a.export_lines('ims_pdn', a.ims.lines) }
		else {}
	}
}

fn (mut a App) load_sbp_sim(tab int) {
	a.sbp.tab = tab
	a.sbp.scroll = 0
	if tab == 0 {
		a.sbp.lines = []string{}
		return
	}
	a.sbp.lines = ['loading...']
	a.render()
	cmds := if tab == 1 {
		[
			'AT+ESIMS?',
			'AT+ESIMINFO?',
			'AT+ESIMAPP?',
			'AT+ESIMEXIST?',
			'AT+EUSIM?',
			'AT+EPINC?',
			'AT+ETESTSIM?',
			'AT+EVSIM?',
		]
	} else {
		['AT+ESMLCK?', 'AT+ECELCK?', 'AT+EDSBP?', 'AT+ESBPID?']
	}
	out, _ := a.exec_batch(cmds, 1500, false)
	a.sbp.lines = out
}

fn (a App) sbp_active_key() string {
	return if a.sbp.custom.len > 0 { a.sbp.custom } else { sbp_cfg_keys[a.sbp.key_i] }
}

fn (mut a App) render_sbp_sim(mut sb strings.Builder) {
	a.draw_chrome(mut sb, 'sbp & sim lock', 'tab switch  up/down move  enter query  ] set SBP  w save  esc menu')
	a.draw_tabs(mut sb, sbp_tabs, a.sbp.tab)
	a.hr(mut sb)
	if a.sbp.tab == 0 {
		rows := [
			' key preset : < ${sbp_cfg_keys[a.sbp.key_i]} >',
			' custom key : ${a.sbp.custom}_',
			' set value  : ${a.sbp.val_str}_',
		]
		a.draw_fields(mut sb, rows, a.sbp.field)
		kname := a.sbp_active_key()
		a.hr(mut sb)
		a.line(mut sb, ' \x1b[2m[enter] query ESBP/ECFGGET/EPVSGET   []] AT+ESBP=5,"${kname}",${a.sbp.val_str}\x1b[0m')
		a.hr(mut sb)
		a.draw_tail_log(mut sb, a.sbp.lines, 13, false)
		return
	}
	a.sbp.scroll = a.draw_scroll_lines(mut sb, a.sbp.lines, a.sbp.scroll, 7)
}

fn (mut a App) handle_sbp_sim_key(k int) {
	if a.sbp.tab == 0 {
		match k {
			key_esc {
				a.view = .menu
				return
			}
			key_tab {
				a.load_sbp_sim(1)
				return
			}
			key_up {
				a.sbp.field = wrap_idx(a.sbp.field, -1, 3)
				return
			}
			key_down {
				a.sbp.field = wrap_idx(a.sbp.field, 1, 3)
				return
			}
			key_enter {
				kname := a.sbp_active_key()
				out, _ := a.exec_batch([
					'AT+ESBP=7,"${kname}"',
					'AT+ECFGGET="${kname}"',
					'AT+EPVSGET="${kname}"',
				], 1200, false)
				a.sbp.lines << out
				return
			}
			`]` {
				kname := a.sbp_active_key()
				cmd := 'AT+ESBP=5,"${kname}",${a.sbp.val_str}'
				r := a.modem.send(cmd, 1500, false)
				a.sbp.lines << '> ${cmd} -> ${ok_err(r.ok)}'
				for l in r.lines {
					a.sbp.lines << '  ${l}'
				}
				return
			}
			else {}
		}
		if a.sbp.field == 1 {
			a.sbp.custom = edit_text(a.sbp.custom, k, 48, false)
			return
		}
		if a.sbp.field == 2 {
			a.sbp.val_str = edit_text(a.sbp.val_str, k, 24, false)
			return
		}
		match k {
			key_left { a.sbp.key_i = wrap_idx(a.sbp.key_i, -1, sbp_cfg_keys.len) }
			key_right { a.sbp.key_i = wrap_idx(a.sbp.key_i, 1, sbp_cfg_keys.len) }
			`w`, `W` { a.export_lines('sbp_cfg', a.sbp.lines) }
			`q` { a.view = .menu }
			else {}
		}
		return
	}

	max_scr := a.scroll_max(a.sbp.lines.len, 7)
	match k {
		key_esc, `q` { a.view = .menu }
		key_tab, key_right, `l` { a.load_sbp_sim(wrap_idx(a.sbp.tab, 1, 3)) }
		key_left, `h` { a.load_sbp_sim(wrap_idx(a.sbp.tab, -1, 3)) }
		key_up, `k` { a.sbp.scroll = max_i(0, a.sbp.scroll - 1) }
		key_down, `j` { a.sbp.scroll = min_i(max_scr, a.sbp.scroll + 1) }
		`r` { a.load_sbp_sim(a.sbp.tab) }
		`w`, `W` { a.export_lines('sim_lock', a.sbp.lines) }
		else {}
	}
}

fn (mut a App) refresh_pwr_misc() {
	out, _ := a.exec_batch([
		'AT+ETHERMAL?',
		'AT+ELCE?',
		'AT+EXLCE?',
		'AT+EUEDRX?',
		'AT+EFD?',
		'AT+EPWM?',
		'AT+ELATENCY?',
		'AT+EPHYCONFIG?',
		'AT+EDRBSTATE?',
	], 1500, false)
	a.pwr.lines = out
}

fn (mut a App) render_pwr_misc(mut sb strings.Builder) {
	a.draw_chrome(mut sb, 'power & l1 misc', 'up/down field  lr val  y apply  r refresh  w save  esc menu')
	rows := [
		' Fast Dormancy (EFD) : < ${a.pwr.fd_mode} >  (0..3)',
		' eDRX NR (EUEDRX=7)  : ${a.pwr.edrx}_  (0..65535)',
		' Modem Sleep (ESLP)  : < ${a.pwr.slp} >  (0/1)',
	]
	a.draw_fields(mut sb, rows, a.pwr.field)
	a.hr(mut sb)
	a.pwr.scroll = a.draw_scroll_lines(mut sb, a.pwr.lines, a.pwr.scroll, 9)
}

fn (mut a App) handle_pwr_misc_key(k int) {
	max_scr := a.scroll_max(a.pwr.lines.len, 9)
	match k {
		key_esc, `q` { a.view = .menu }
		key_up { a.pwr.field = wrap_idx(a.pwr.field, -1, 3) }
		key_down { a.pwr.field = wrap_idx(a.pwr.field, 1, 3) }
		`k` { a.pwr.scroll = max_i(0, a.pwr.scroll - 1) }
		`j` { a.pwr.scroll = min_i(max_scr, a.pwr.scroll + 1) }
		key_left, `h`, key_right, `l` {
			d := if k == key_left || k == `h` { -1 } else { 1 }
			if a.pwr.field == 0 {
				a.pwr.fd_mode = wrap_idx(a.pwr.fd_mode, d, 4)
			} else if a.pwr.field == 2 {
				a.pwr.slp = 1 - a.pwr.slp
			}
		}
		`y`, `Y`, key_enter {
			cmd := match a.pwr.field {
				0 { 'AT+EFD=${a.pwr.fd_mode}' }
				1 { 'AT+EUEDRX=7,${a.pwr.edrx}' }
				else { 'AT+ESLP=${a.pwr.slp}' }
			}
			r := a.modem.send(cmd, 1500, false)
			a.status_msg = '${cmd} -> ${ok_err(r.ok)}'
			a.refresh_pwr_misc()
		}
		`r` { a.refresh_pwr_misc() }
		`w`, `W` { a.export_lines('pwr_misc', a.pwr.lines) }
		else {
			if a.pwr.field == 1 {
				a.pwr.edrx = edit_text(a.pwr.edrx, k, 6, true)
			}
		}
	}
}

fn (mut a App) render_tpc_ctrl(mut sb strings.Builder) {
	a.draw_chrome(mut sb, 'tpc & power ctrl', 'up/down field  lr val  enter send  q/esc menu')
	a.line(mut sb, ' \x1b[1mNR TPC / TX Power Control (dhl_inject & EMAXPWR)\x1b[0m')
	a.hr(mut sb)
	rows := [
		' path index        : < ${a.tpc.path} >  (0..2)',
		' PA gain idx       : < ${a.tpc.pa_idx} >  [enter -> NL1_TPC_FIXGAIN_PA_IDX_PATH_${a.tpc.path}]',
		' RF gain idx       : < ${a.tpc.rf_idx} >  [enter -> NL1_TPC_FIXGAIN_RF_IDX_PATH_${a.tpc.path}]',
		' GBB2 gain         : < ${a.tpc.gbb2} >  [enter -> NL1_TPC_FIXGAIN_GBB2_PATH_${a.tpc.path}]',
		' Force Fixgain     : [enter -> NL1_TPC_FORCE_FIXGAIN_MODE]',
		' Force Normal      : [enter -> NL1_TPC_FORCE_NORMAL_MODE]',
		' Bypass AMPR       : [enter -> NL1_TXPWR_BYPASS_AMPR]',
		' Enable AMPR       : [enter -> NL1_TXPWR_ENABLE_AMPR]',
		' Query Power/Max   : [enter -> ETXPWR / EMAXPWR / EPWM]',
	]
	a.draw_fields(mut sb, rows, a.tpc.field)
	a.draw_tail_log(mut sb, a.log_lines, 15, true)
}

fn (mut a App) handle_tpc_ctrl_key(k int) {
	match k {
		key_esc, `q` { a.view = .menu }
		key_up, `k` { a.tpc.field = wrap_idx(a.tpc.field, -1, 9) }
		key_down, `j` { a.tpc.field = wrap_idx(a.tpc.field, 1, 9) }
		key_left, `h`, key_right, `l` {
			d := if k == key_left || k == `h` { -1 } else { 1 }
			match a.tpc.field {
				0 { a.tpc.path = wrap_idx(a.tpc.path, d, 3) }
				1 { a.tpc.pa_idx = clamp_i(a.tpc.pa_idx + d, 0, 255) }
				2 { a.tpc.rf_idx = clamp_i(a.tpc.rf_idx + d, 0, 255) }
				3 { a.tpc.gbb2 = clamp_i(a.tpc.gbb2 + d, 0, 255) }
				else {}
			}
		}
		key_enter, `y`, `Y` {
			match a.tpc.field {
				1 { a.log_send('AT+EGMC=1,"dhl_inject_string","NL1_TPC_FIXGAIN_PA_IDX_PATH_${a.tpc.path}",${a.tpc.pa_idx}', 1500) }
				2 { a.log_send('AT+EGMC=1,"dhl_inject_string","NL1_TPC_FIXGAIN_RF_IDX_PATH_${a.tpc.path}",${a.tpc.rf_idx}', 1500) }
				3 { a.log_send('AT+EGMC=1,"dhl_inject_string","NL1_TPC_FIXGAIN_GBB2_PATH_${a.tpc.path}",${a.tpc.gbb2}', 1500) }
				4 { a.log_send('AT+EGMC=1,"dhl_inject_string","NL1_TPC_FORCE_FIXGAIN_MODE",1', 1500) }
				5 { a.log_send('AT+EGMC=1,"dhl_inject_string","NL1_TPC_FORCE_NORMAL_MODE",1', 1500) }
				6 { a.log_send('AT+EGMC=1,"dhl_inject_string","NL1_TXPWR_BYPASS_AMPR",1', 1500) }
				7 { a.log_send('AT+EGMC=1,"dhl_inject_string","NL1_TXPWR_ENABLE_AMPR",1', 1500) }
				8 {
					a.log_send('AT+ETXPWR?', 1000)
					a.log_send('AT+EMAXPWR?', 1000)
					a.log_send('AT+EPWM?', 1000)
				}
				else {}
			}
		}
		else {}
	}
}

fn (mut a App) render_iq_sniffer(mut sb strings.Builder) {
	a.draw_chrome(mut sb, 'iq & sniffer', 'up/down item  lr/type edit  enter run  w save  esc menu')
	rows := [
		' RXDFE ant_path : < ${a.iqs.ant_path} >  (0..3)',
		' RXDFE node     : < ${a.iqs.node} >  (0..15)',
		' Target PCI     : ${a.iqs.pci}_',
		' Sniffer C-RNTI : ${a.iqs.crnti}_',
		' TXDFE node     : < ${tx_dump_nodes[a.iqs.tx_dump]} >',
		' [RUN] RXDFE IQ Dump (set path/node + trigger)',
		' [RUN] Arm Conditional IQ Capture (reset + PCI + trig)',
		' [RUN] Arm PDCCH Sniffer (CRNTI lower/upper)',
		' [RUN] Trigger TXDFE Dump + dhl_ondemand_dump',
	]
	a.draw_fields(mut sb, rows, a.iqs.field)
	a.draw_tail_log(mut sb, a.log_lines, 15, true)
}

fn (mut a App) handle_iq_sniffer_key(k int) {
	match k {
		key_esc, `q` { a.view = .menu }
		key_up { a.iqs.field = wrap_idx(a.iqs.field, -1, 9) }
		key_down { a.iqs.field = wrap_idx(a.iqs.field, 1, 9) }
		key_left, key_right {
			d := if k == key_left { -1 } else { 1 }
			match a.iqs.field {
				0 { a.iqs.ant_path = wrap_idx(a.iqs.ant_path, d, 4) }
				1 { a.iqs.node = wrap_idx(a.iqs.node, d, 16) }
				4 { a.iqs.tx_dump = wrap_idx(a.iqs.tx_dump, d, tx_dump_nodes.len) }
				else {}
			}
		}
		`w`, `W` { a.export_lines('iq_sniffer', a.log_lines) }
		key_enter, `y`, `Y` {
			match a.iqs.field {
				5 {
					a.log_send('AT+EGMC=1,"dhl_inject_string","NL1_RXDFE_SET_IQ_DUMP_ANT_PATH",${a.iqs.ant_path}', 1500)
					a.log_send('AT+EGMC=1,"dhl_inject_string","NL1_RXDFE_SET_IQ_DUMP_NODE",${a.iqs.node}', 1500)
					a.log_send('AT+EGMC=1,"dhl_inject_string","NL1_RXDFE_TRIGGER_IQ_DUMP",1', 1500)
				}
				6 {
					pci := parse_i32_def(a.iqs.pci, 0)
					a.log_send('AT+EGMC=1,"dhl_inject_string","NL1_RX_IQ_CAPTURE_RESET",1', 1500)
					a.log_send('AT+EGMC=1,"dhl_inject_string","NL1_RX_IQ_CAPTURE_SET_PCI_LSB",${pci & 0xff}', 1500)
					a.log_send('AT+EGMC=1,"dhl_inject_string","NL1_RX_IQ_CAPTURE_SET_PCI_MSB",${(pci >> 8) & 0xff}', 1500)
					a.log_send('AT+EGMC=1,"dhl_inject_string","NL1_RX_IQ_CAPTURE_SET_CONDITIONAL_TRIG_VALID",1', 1500)
				}
				7 {
					cr := parse_i32_def(a.iqs.crnti, 65535)
					a.log_send('AT+EGMC=1,"dhl_inject_string","NL1_RX_SNIFFER_CRNTI_LOWER_BYTE",${cr & 0xff}', 1500)
					a.log_send('AT+EGMC=1,"dhl_inject_string","NL1_RX_SNIFFER_CRNTI_UPPER_BYTE",${(cr >> 8) & 0xff}', 1500)
				}
				8 {
					a.log_send('AT+EGMC=1,"dhl_inject_string","${tx_dump_nodes[a.iqs.tx_dump]}",1', 1500)
					a.log_send('AT+EGMC=1,"dhl_ondemand_dump",1', 2000)
				}
				else {}
			}
		}
		else {
			if a.iqs.field == 2 {
				a.iqs.pci = edit_text(a.iqs.pci, k, 4, true)
			} else if a.iqs.field == 3 {
				a.iqs.crnti = edit_text(a.iqs.crnti, k, 5, true)
			}
		}
	}
}

fn (a App) chlock_cmd() string {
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
	rows := [
		' rat      : < ${rat_lbl} >',
		' gsm1900  : < ${g1900} >',
		' arfcn    : ${a.cl_arfcn}_  (${mhz})',
		' cell/pci : ${a.cl_pci}_',
		' mode     : < ${chlock_modes[a.cl_mode_i]} >',
	]
	a.draw_fields(mut sb, rows, a.cl_field)
	a.hr(mut sb)
	a.line(mut sb, ' \x1b[2mcmd: ${a.chlock_cmd()}\x1b[0m')
	a.line(mut sb, ' \x1b[2mnote: toggle Airplane Mode or press [r] to apply\x1b[0m')
	a.draw_tail_log(mut sb, a.log_lines, 16, true)
}

fn (mut a App) handle_chlock_key(k int) {
	match k {
		key_esc { a.view = .menu }
		key_up { a.cl_field = wrap_idx(a.cl_field, -1, 5) }
		key_down { a.cl_field = wrap_idx(a.cl_field, 1, 5) }
		key_left, key_right {
			d := if k == key_left { -1 } else { 1 }
			if a.cl_field == 0 {
				a.cl_rat_i = wrap_idx(a.cl_rat_i, d, chlock_rats.len)
			} else if a.cl_field == 1 {
				a.cl_gsm1900 = 1 - a.cl_gsm1900
			} else if a.cl_field == 4 {
				a.cl_mode_i = wrap_idx(a.cl_mode_i, d, chlock_modes.len)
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
			a.log_lines << '> AT+CFUN=1,1 -> ${if r.ok { 'OK' } else { 'sent' }}'
		}
		else {
			if a.cl_field == 2 {
				a.cl_arfcn = edit_text(a.cl_arfcn, k, 8, true)
			} else if a.cl_field == 3 {
				a.cl_pci = edit_text(a.cl_pci, k, 4, true)
			}
		}
	}
}

fn (a App) ant_egmc_key() string {
	return if a.ant_target == 1 { 'nr_rx_path' } else { 'rx_path' }
}

fn (a App) ant_cmd() string {
	key := a.ant_egmc_key()
	if !a.ant_force {
		return 'AT+EGMC=1,"${key}",0'
	}
	m2 := ant_2rx_masks[a.ant_2rx_i].val
	m4 := ant_4rx_masks[a.ant_4rx_i].val
	return 'AT+EGMC=1,"${key}",1,1,${m2},${m4},${m2},${m4}'
}

fn (mut a App) render_antenna(mut sb strings.Builder) {
	a.draw_chrome(mut sb, 'antenna rx', 'up/down field  lr change  enter apply  s rssi  r refresh  esc menu')
	cur := if a.ant_current.len > 0 { a.ant_current } else { '-' }
	a.line(mut sb, ' current : ${cur}')
	if a.ant_rssi.len > 0 {
		a.line(mut sb, ' rx_rssi : ${a.ant_rssi}')
	}
	a.hr(mut sb)
	f_s := if a.ant_force { 'ENABLE (1)' } else { 'DISABLE (0)' }
	m2 := ant_2rx_masks[a.ant_2rx_i]
	m4 := ant_4rx_masks[a.ant_4rx_i]
	rows := [
		' target   : < ${ant_targets[a.ant_target]} >',
		' force rx : < ${f_s} >',
		' 2Rx mask : < ${m2.val} - ${m2.label} >',
		' 4Rx mask : < ${m4.val} - ${m4.label} >',
	]
	a.draw_fields(mut sb, rows, a.ant_field)
	a.hr(mut sb)
	a.line(mut sb, ' \x1b[2mcmd: ${a.ant_cmd()}\x1b[0m')
	a.draw_tail_log(mut sb, a.log_lines, 15, true)
}

fn (mut a App) handle_antenna_key(k int) {
	match k {
		key_up, `k` { a.ant_field = wrap_idx(a.ant_field, -1, 4) }
		key_down, `j` { a.ant_field = wrap_idx(a.ant_field, 1, 4) }
		key_left, `h`, key_right, `l` {
			d := if k == key_left || k == `h` { -1 } else { 1 }
			match a.ant_field {
				0 {
					a.ant_target = 1 - a.ant_target
					a.refresh_antenna()
				}
				1 { a.ant_force = !a.ant_force }
				2 { a.ant_2rx_i = wrap_idx(a.ant_2rx_i, d, ant_2rx_masks.len) }
				else { a.ant_4rx_i = wrap_idx(a.ant_4rx_i, d, ant_4rx_masks.len) }
			}
		}
		key_enter {
			cmd := a.ant_cmd()
			r := a.modem.send(cmd, 2000, false)
			a.log_lines << '> ${cmd} -> ${ok_err(r.ok)}'
			a.refresh_antenna()
		}
		`s`, `S` {
			a.sample_ant_rssi()
			a.log_lines << '> rx_rssi -> ${a.ant_rssi}'
		}
		`r` { a.refresh_antenna() }
		key_esc, `q` { a.view = .menu }
		else {}
	}
}

fn (a App) force_tx_cmd() !string {
	rat := parse_i32_def(tas_rats[a.ftx.rat_i][1], 3)
	st_tx := if a.ftx.mode == 1 { '${a.ftx.state_tx}' } else { '' }
	st_rx := if a.ftx.mode == 1 { '${a.ftx.state_rx}' } else { '' }

	if rat == 6 {
		if a.ftx.mode == 2 {
			return error('LTE_TDD read unsupported')
		}
		return 'AT+EGMC=1,"lte_tdd_tx_rx",${a.ftx.mode},${st_tx},${st_rx}'
	}
	if a.ftx.scope == 0 && a.ftx.band.len == 0 {
		return error('empty band')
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
	rows := [
		' scope    : < ${tas_scopes[a.ftx.scope]} >',
		' mode     : < ${tas_modes[a.ftx.mode]} >',
		' rat      : < ${rat_lbl} >',
		' band     : ${a.ftx.band}_',
		' state tx : < ${a.ftx.state_tx} >  (0..23)',
		' state rx : < ${a.ftx.state_rx} >  (NR / LTE_TDD)',
	]
	a.draw_fields(mut sb, rows, a.ftx.field)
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
		a.line(mut sb, ' \x1b[1mWARN:\x1b[0m writes NVRAM')
	}
	a.draw_tail_log(mut sb, a.log_lines, 15, true)
}

fn (mut a App) handle_force_tx_key(k int) {
	match k {
		key_esc, `q` { a.view = .menu }
		key_up, `k` { a.ftx.field = wrap_idx(a.ftx.field, -1, 6) }
		key_down, `j` { a.ftx.field = wrap_idx(a.ftx.field, 1, 6) }
		key_left, `h`, key_right, `l` {
			d := if k == key_left || k == `h` { -1 } else { 1 }
			match a.ftx.field {
				0 { a.ftx.scope = 1 - a.ftx.scope }
				1 { a.ftx.mode = wrap_idx(a.ftx.mode, d, tas_modes.len) }
				2 { a.ftx.rat_i = wrap_idx(a.ftx.rat_i, d, tas_rats.len) }
				4 { a.ftx.state_tx = wrap_idx(a.ftx.state_tx, d, 24) }
				5 { a.ftx.state_rx = wrap_idx(a.ftx.state_rx, d, 24) }
				else {}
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
			if a.ftx.field == 3 {
				a.ftx.band = edit_text(a.ftx.band, k, 4, true)
			}
		}
	}
}

fn (mut a App) render_band_5g(mut sb strings.Builder) {
	a.draw_chrome(mut sb, '5g / ca / bands', 'up/down field  lr change  enter apply  b bands  m mimo  r refresh  esc menu')
	ca_s := if a.b5_ca_on == 1 { '1 (ON)' } else { '0 (OFF)' }
	hp_s := if a.b5_hpue == 1 { '1 (ON)' } else { '0 (OFF)' }
	ts_s := if a.b5_testsim == 1 { '1 (ON)' } else { '0 (OFF)' }
	rows := [
		' 5G option (E5GOPT)   : < ${opt_5g_modes[a.b5_opt_i][0]} (${opt_5g_modes[a.b5_opt_i][1]}) >',
		' LTE CA    (ECASW)    : < ${ca_s} >',
		' LTE HPUE  (SBP_HPUE) : < ${hp_s} >',
		' Test SIM  (ETESTSIM) : < ${ts_s} >',
	]
	a.draw_fields(mut sb, rows, a.b5_field)
	a.hr(mut sb)
	limit := max_i(4, a.rows - 11)
	for i, l in a.b5_info {
		if i >= limit {
			break
		}
		a.line(mut sb, ' ${l}')
	}
}

fn (mut a App) handle_band_5g_key(k int) {
	match k {
		key_up, `k` { a.b5_field = wrap_idx(a.b5_field, -1, 4) }
		key_down, `j` { a.b5_field = wrap_idx(a.b5_field, 1, 4) }
		key_left, `h`, key_right, `l` {
			d := if k == key_left || k == `h` { -1 } else { 1 }
			match a.b5_field {
				0 { a.b5_opt_i = wrap_idx(a.b5_opt_i, d, opt_5g_modes.len) }
				1 { a.b5_ca_on = 1 - a.b5_ca_on }
				2 { a.b5_hpue = 1 - a.b5_hpue }
				else { a.b5_testsim = 1 - a.b5_testsim }
			}
		}
		key_enter {
			cmd := match a.b5_field {
				0 { 'AT+E5GOPT=${opt_5g_modes[a.b5_opt_i][0]}' }
				1 { 'AT+ECASW=${a.b5_ca_on}' }
				2 { 'AT+ESBP=5,"SBP_HPUE",${a.b5_hpue}' }
				else { 'AT+ETESTSIM=${a.b5_testsim}' }
			}
			r := a.modem.send(cmd, 2000, false)
			a.status_msg = '${cmd} -> ${ok_err(r.ok)}'
			a.refresh_band_5g()
		}
		`r` { a.refresh_band_5g() }
		`b`, `B` {
			a.view = .band_select
			a.load_band_select()
		}
		`m`, `M` {
			a.mimo.field = 0
			a.view = .rx_mimo
			a.refresh_rx_mimo()
		}
		key_esc, `q` { a.view = .menu }
		else {}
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
	mut rows := []string{}
	for i, lbl in rx_mimo_labels {
		chk := if v[i] != 0 { '[x]' } else { '[ ]' }
		rows << ' ${chk} ${lbl}'
	}
	a.draw_fields(mut sb, rows, a.mimo.field)
	a.hr(mut sb)
	a.line(mut sb, ' \x1b[2mcmd: ${a.mimo_cmd()}\x1b[0m')
	a.line(mut sb, ' \x1b[2mnote: press R to reboot modem\x1b[0m')
}

fn (mut a App) handle_rx_mimo_key(k int) {
	match k {
		key_esc, `q` {
			a.view = .band_5g
			a.refresh_band_5g()
		}
		key_up, `k` { a.mimo.field = wrap_idx(a.mimo.field, -1, 6) }
		key_down, `j` { a.mimo.field = wrap_idx(a.mimo.field, 1, 6) }
		` `, key_left, key_right, `h`, `l` {
			a.mimo.vals[a.mimo.field] = 1 - a.mimo.vals[a.mimo.field]
		}
		`y`, `Y`, key_enter {
			cmd := a.mimo_cmd()
			r := a.modem.send(cmd, 2000, false)
			a.status_msg = '${cmd} -> ${ok_err(r.ok)} (R reboot)'
			a.refresh_rx_mimo()
		}
		`r` { a.refresh_rx_mimo() }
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
			words := if force_words > 0 { force_words } else { (hex_s.len + 7) / 8 }
			target_len := words * 8
			if hex_s.len < target_len {
				hex_s = rep(`0`, target_len - hex_s.len) + hex_s
			}
			mut out := []u32{len: words}
			for i := 0; i < words; i++ {
				out[i] = u32(strconv.parse_uint(hex_s[i * 8..(i + 1) * 8], 16, 32) or { 0 })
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

	mut seen_gsm := u32(0)
	for b in [1, 3, 4, 7] {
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
		cur_w := if w < a.bs.nr_cur.len { a.bs.nr_cur[w] } else { u32(0) }
		for b := 0; b < 32; b++ {
			mask := u32(1) << u32(b)
			if (a.bs.nr_sup[w] & mask) != 0 {
				bnum := w * 32 + b + 1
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
	a.status_msg = 'bands loaded (ext:${a.bs.lte_extend} nr:${a.bs.has_nr})'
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
		return error('keep >=1 GSM band')
	}
	if a.bs.epbse_cur[1] != 0 && g[1] == 0 {
		return error('keep >=1 UMTS band')
	}
	mut cur_lte := u32(0)
	mut new_lte := u32(0)
	for w := 2; w < 10; w++ {
		cur_lte |= a.bs.epbse_cur[w]
		new_lte |= g[w]
	}
	if cur_lte != 0 && new_lte == 0 {
		return error('keep >=1 LTE band')
	}
	if a.bs.has_nr && any_u32_nonzero(a.bs.nr_cur) && !any_u32_nonzero(nr) {
		return error('keep >=1 NR band')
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
		a.status_msg = 'epbse fail'
		return
	}
	if epbseh.len > 0 {
		r2 := a.modem.send(epbseh, 2500, false)
		if !r2.ok {
			a.status_msg = 'epbseh fail'
			return
		}
	}
	a.load_band_select()
	a.status_msg = 'bands applied (R reboot)'
}

fn (mut a App) render_band_select(mut sb strings.Builder) {
	a.draw_chrome(mut sb, 'band select', 'tab rat  space toggle  o only  a all  d orig  y apply  R reboot  esc back')
	mut tabs := []string{}
	for t, name in band_rat_names {
		idxs := a.tab_entry_indices(t)
		mut on := 0
		for i in idxs {
			if a.bs.entries[i].enabled {
				on++
			}
		}
		tabs << '${name}(${on}/${idxs.len})'
	}
	a.draw_tabs(mut sb, tabs, a.bs.tab)
	a.hr(mut sb)

	idxs := a.tab_entry_indices(a.bs.tab)
	vis := max_i(4, a.rows - 10)
	if idxs.len == 0 {
		a.line(mut sb, ' \x1b[2m(no ${band_rat_names[a.bs.tab]} bands)\x1b[0m')
	} else {
		a.bs.sel = clamp_i(a.bs.sel, 0, idxs.len - 1)
		if a.bs.sel < a.bs.scroll {
			a.bs.scroll = a.bs.sel
		} else if a.bs.sel >= a.bs.scroll + vis {
			a.bs.scroll = a.bs.sel - vis + 1
		}
		end := min_i(a.bs.scroll + vis, idxs.len)
		for row := a.bs.scroll; row < end; row++ {
			e := a.bs.entries[idxs[row]]
			chk := if e.enabled { '[x]' } else { '[ ]' }
			a.draw_field(mut sb, ' ${chk} ${e.label}', row == a.bs.sel)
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
			a.bs.tab = wrap_idx(a.bs.tab, 1, 4)
			a.bs.sel = 0
			a.bs.scroll = 0
		}
		key_left, `h` {
			a.bs.tab = wrap_idx(a.bs.tab, -1, 4)
			a.bs.sel = 0
			a.bs.scroll = 0
		}
		key_up, `k` { a.bs.sel = wrap_idx(a.bs.sel, -1, idxs.len) }
		key_down, `j` { a.bs.sel = wrap_idx(a.bs.sel, 1, idxs.len) }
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
					a.bs.entries[ei].enabled = ei == target
				}
				a.status_msg = 'only ${a.bs.entries[target].label} (y apply)'
			}
		}
		`a`, `A` {
			for ei in idxs {
				a.bs.entries[ei].enabled = true
			}
			a.status_msg = 'all ${band_rat_names[a.bs.tab]} enabled'
		}
		`d`, `D` {
			a.bs.epbse_cur = a.bs.epbse_orig
			a.bs.nr_cur = a.bs.nr_orig.clone()
			a.rebuild_band_entries()
			a.status_msg = 'restored orig (y apply)'
		}
		`y`, `Y`, key_enter { a.apply_band_select() }
		`r` { a.load_band_select() }
		`R` {
			r := a.modem.send('AT+CFUN=1,1', 2500, false)
			a.status_msg = 'AT+CFUN=1,1 -> ${ok_err(r.ok)}'
		}
		else {}
	}
}

fn (mut a App) render_log_view(mut sb strings.Builder, title string, footer string) {
	a.draw_chrome(mut sb, title, footer)
	a.draw_tail_log(mut sb, a.log_lines, 5, false)
}

fn (mut a App) handle_probe_key(k int) {
	match k {
		`r` { a.run_probe_view() }
		`w`, `W` { a.export_lines('probe', a.log_lines) }
		key_esc, `q` { a.view = .menu }
		else {}
	}
}

fn (mut a App) render_mipi_cfg(mut sb strings.Builder) {
	a.draw_chrome(mut sb, 'mipi scan', 'left/right ports  y start  esc back')
	a.line(mut sb, ' \x1b[1mMIPI RFFE read-only bus scan\x1b[0m')
	a.hr(mut sb)
	a.line(mut sb, ' ports to scan : 0..${a.mipi_max_port}  (usid 0..15, reg 0x1E)')
	a.line(mut sb, ' sequence      : CFUN=0 -> EGCMD=53 -> scan -> CFUN=1,1')
	a.hr(mut sb)
	a.line(mut sb, ' \x1b[1mNotice:\x1b[0m Airplane Mode first; link restarts.')
}

fn (mut a App) handle_mipi_cfg_key(k int) {
	match k {
		key_left, `h` { a.mipi_max_port = max_i(0, a.mipi_max_port - 1) }
		key_right, `l` { a.mipi_max_port = min_i(3, a.mipi_max_port + 1) }
		`y`, `Y` { a.run_mipi_scan() }
		key_esc, `q`, `n` { a.view = .menu }
		else {}
	}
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
		a.line(mut sb, ' \x1b[2m(no devices)\x1b[0m')
		return
	}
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

fn (mut a App) handle_mipi_run_key(k int) {
	match k {
		key_up, `k` { a.mipi_sel = wrap_idx(a.mipi_sel, -1, a.mipi_devs.len) }
		key_down, `j` { a.mipi_sel = wrap_idx(a.mipi_sel, 1, a.mipi_devs.len) }
		`d`, `D` {
			if a.mipi_done && a.mipi_devs.len > 0 && a.mipi_sel < a.mipi_devs.len {
				a.run_mipi_dump(a.mipi_devs[a.mipi_sel], false)
			}
		}
		`r` { a.run_mipi_scan() }
		key_esc, `q` { a.view = .menu }
		else {}
	}
}

fn (a App) format_mipi_dump_row(base int) string {
	mut row := '0x${base:02X}:'
	for off := 0; off < 8; off++ {
		idx := base + off
		if idx < a.mipi_dump_regs.len && a.mipi_dump_regs[idx] >= 0 {
			row += ' ${a.mipi_dump_regs[idx]:02X}'
		} else {
			row += ' --'
		}
	}
	return row
}

fn (a App) format_mipi_dump_export() []string {
	d := a.mipi_dump_dev
	mode_s := if a.mipi_dump_ext { 'EXT 0x00..0xFF' } else { 'STD 0x00..0x1F' }
	mut out := []string{cap: 36}
	out << 'MIPI RFFE dump port=${d.port} usid=0x${d.usid:02X} man=0x${d.man_id:04X} (${d.vendor}) [${mode_s}]'
	out << 'addr   +0 +1 +2 +3 +4 +5 +6 +7'
	for base := 0; base < a.mipi_dump_regs.len; base += 8 {
		out << a.format_mipi_dump_row(base)
	}
	return out
}

fn (mut a App) render_mipi_dump(mut sb strings.Builder) {
	d := a.mipi_dump_dev
	foot := if a.mipi_dump_ext {
		'lr page (${a.mipi_dump_page + 1}/8)  s std  w save  esc back'
	} else {
		'e ext 0x00..FF  w save  esc back'
	}
	mode_s := if a.mipi_dump_ext { 'EXT page ${a.mipi_dump_page + 1}/8' } else { 'STD 0x00..0x1F' }
	a.draw_chrome(mut sb, 'mipi regs', foot)
	a.line(mut sb, ' \x1b[1mport ${d.port}  usid 0x${d.usid:02X}  man 0x${d.man_id:04X} (${d.vendor})  [${mode_s}]\x1b[0m')
	a.hr(mut sb)
	a.line(mut sb, ' addr  +0 +1 +2 +3 +4 +5 +6 +7')
	page_base := if a.mipi_dump_ext { a.mipi_dump_page * 32 } else { 0 }
	for row_off := 0; row_off < 32; row_off += 8 {
		a.line(mut sb, ' ' + a.format_mipi_dump_row(page_base + row_off))
	}
	a.hr(mut sb)
	a.line(mut sb, ' \x1b[2m0x1D=ProductID  0x1E=ManID[7:0]  0x1F=ManID[9:8]+USID\x1b[0m')
}

fn (mut a App) handle_mipi_dump_key(k int) {
	match k {
		key_esc, `q` { a.view = .mipi_run }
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
		`w`, `W` {
			tag := 'mipi_p${a.mipi_dump_dev.port}_u${a.mipi_dump_dev.usid:02x}'
			a.export_lines(tag, a.format_mipi_dump_export())
		}
		key_left, `h`, key_right, `l` {
			if a.mipi_dump_ext {
				d := if k == key_left || k == `h` { -1 } else { 1 }
				a.mipi_dump_page = wrap_idx(a.mipi_dump_page, d, 8)
			}
		}
		else {}
	}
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
	return if a.tuner.dat_on { 'AT+ERFIDX=0,${a.tuner.dat_idx}' } else { 'AT+ERFIDX=0,-1' }
}

fn (mut a App) run_bpi_read() {
	a.status_msg = 'reading BPI...'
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
	a.status_msg = if ok { 'BPI ok (reset sent)' } else { 'BPI fail (reset sent)' }
}

fn format_bpi_bits(val u64, hi int, lo int) string {
	mut sb := strings.new_builder(20)
	for b := hi; b >= lo; b-- {
		sb.write_u8(if (val & (u64(1) << u64(b))) != 0 { `1` } else { `0` })
		if b % 4 == 0 && b > lo {
			sb.write_u8(` `)
		}
	}
	return sb.str()
}

fn (mut a App) render_ant_tuner(mut sb strings.Builder) {
	a.draw_chrome(mut sb, 'antenna tuner', 'up/down dat  left/right change  enter set dat  b read bpi  esc menu')
	a.line(mut sb, ' \x1b[1mDAT (Dynamic Antenna Tuning)\x1b[0m')
	dat_s := if a.tuner.dat_on { 'ENABLE' } else { 'DISABLE (-1)' }
	rows := [
		' dat mode  : < ${dat_s} >',
		' dat index : < ${a.tuner.dat_idx} >  (0..15)',
	]
	a.draw_fields(mut sb, rows, a.tuner.field)
	a.line(mut sb, ' \x1b[2mcmd: ${a.dat_cmd()}\x1b[0m')
	a.hr(mut sb)
	a.line(mut sb, ' \x1b[1mBPI Pins (read-only, offline)\x1b[0m')
	if a.tuner.bpi_valid {
		a.line(mut sb, ' BPI1 : 0x${a.tuner.bpi_d1:08X}   BPI2 : 0x${a.tuner.bpi_d2:08X}')
		a.line(mut sb, ' pin 31..16 : ${format_bpi_bits(a.tuner.bpi_d1, 31, 16)}')
		a.line(mut sb, ' pin 15..0  : ${format_bpi_bits(a.tuner.bpi_d1, 15, 0)}')
	} else {
		a.line(mut sb, ' \x1b[2m[b] read BPI (CFUN=0 -> EGCMD=53 -> CFUN=1,1)\x1b[0m')
	}
	a.draw_tail_log(mut sb, a.log_lines, 15, true)
}

fn (mut a App) handle_ant_tuner_key(k int) {
	match k {
		key_esc, `q` { a.view = .menu }
		key_up, `k`, key_down, `j` { a.tuner.field = 1 - a.tuner.field }
		key_left, `h`, key_right, `l` {
			d := if k == key_left || k == `h` { -1 } else { 1 }
			if a.tuner.field == 0 {
				a.tuner.dat_on = !a.tuner.dat_on
			} else {
				a.tuner.dat_idx = wrap_idx(a.tuner.dat_idx, d, 16)
			}
		}
		`y`, `Y`, key_enter {
			cmd := a.dat_cmd()
			r := a.modem.send(cmd, 2000, false)
			a.log_lines << '> ${cmd} -> ${ok_err(r.ok)}'
			a.status_msg = '${cmd} -> ${ok_err(r.ok)}'
		}
		`b`, `B` { a.run_bpi_read() }
		else {}
	}
}

fn (mut a App) poll_thermal() {
	r := a.modem.send('AT+ETHERMAL?', 1000, false)
	a.tx_thermal = if r.lines.len > 0 { r.lines[0] } else { ok_err(r.ok) }
}

fn (a App) gsm_cmd() string {
	p := gsm_presets[a.gsm_idx]
	return 'AT+ERFTX=2,1,${p.ch},4100,${p.band},${a.gsm_tsc},${a.gsm_pcl},${a.gsm_pat}'
}

fn (a App) lte_cmd() string {
	p := lte_presets[a.lte_idx]
	return 'AT+ERFTX=6,0,2,${p.band},3,${p.freq},${p.is_fdd},0,0,0,1,0,${a.lte_power}'
}

fn (a App) nr_cmd() string {
	p := nr_presets[a.nr_idx]
	return 'AT+EGMC=1,"NrForcedTx",2,${p.band},${p.freq},${a.nr_power}'
}

fn (mut a App) render_gsm_tx(mut sb strings.Builder) {
	active := a.tx_active == .gsm
	foot := if active {
		'lr step PCL  t thermal  s/esc stop & reset'
	} else {
		'up/down field  lr value  t thermal  y start  esc back'
	}
	a.draw_chrome(mut sb, 'gsm 2g tx', foot)

	p := gsm_presets[a.gsm_idx]
	state_s := if active { '\x1b[7m TX ACTIVE \x1b[0m' } else { 'IDLE' }
	th_s := if a.tx_thermal.len > 0 { '  |  ${a.tx_thermal}' } else { '' }
	a.line(mut sb, ' state   : ${state_s}${th_s}')
	a.hr(mut sb)

	pcl_note := if a.gsm_pcl == p.pcl_max { 'min pwr' } else { 'higher PCL = lower pwr' }
	rows := [
		' band    : < ${p.label} >',
		' pcl     : < ${a.gsm_pcl} >  (${p.pcl_min}..${p.pcl_max}, ${pcl_note})',
		' tsc     : < ${a.gsm_tsc} >  (0..7)',
		' pattern : < ${a.gsm_pat} >  (0..6)',
	]
	a.draw_fields(mut sb, rows, if active { 1 } else { a.gsm_field })
	a.hr(mut sb)
	a.line(mut sb, ' \x1b[2mcmd: ${a.gsm_cmd()}\x1b[0m')
	if active {
		a.line(mut sb, ' [s/esc] stop (AT+ERFTX=2,0) & reset')
	} else {
		a.line(mut sb, ' \x1b[1mSafety:\x1b[0m Airplane Mode ON first; [y] start')
	}
	a.draw_tail_log(mut sb, a.log_lines, 15, true)
}

fn (mut a App) render_tx(mut sb strings.Builder, is_nr bool) {
	title := if is_nr { 'nr cw tx' } else { 'lte cw tx' }
	active := (is_nr && a.tx_active == .nr) || (!is_nr && a.tx_active == .lte)
	foot := if active {
		'lr step power  t thermal  s/esc stop & reset'
	} else {
		'up/down field  lr value  t thermal  y start  esc back'
	}
	a.draw_chrome(mut sb, title, foot)

	preset := if is_nr { nr_presets[a.nr_idx] } else { lte_presets[a.lte_idx] }
	pwr := if is_nr { a.nr_power } else { a.lte_power }
	cmd := if is_nr { a.nr_cmd() } else { a.lte_cmd() }

	state_s := if active { '\x1b[7m TX ACTIVE \x1b[0m' } else { 'IDLE' }
	th_s := if a.tx_thermal.len > 0 { '  |  ${a.tx_thermal}' } else { '' }
	a.line(mut sb, ' state   : ${state_s}${th_s}')
	a.hr(mut sb)

	rows := [
		' band    : < ${preset.label} >',
		' power   : < ${pwr} dBm >  (range -50..0)',
	]
	a.draw_fields(mut sb, rows, if active { 1 } else { a.tx_field })
	a.hr(mut sb)
	a.line(mut sb, ' \x1b[2mcmd: ${cmd}\x1b[0m')
	a.line(mut sb, '')
	if active {
		a.line(mut sb, ' [s/esc] stop TX & reset modem')
	} else {
		a.line(mut sb, ' \x1b[1mSafety:\x1b[0m Airplane Mode ON; low power; [y] EFUN=0 + TX')
	}
	a.draw_tail_log(mut sb, a.log_lines, 14, true)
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

fn (mut a App) handle_digrf_key(k int) {
	if a.tx_active == .digrf {
		if k == `s` || k == key_esc || k == `q` {
			a.stop_active_tx(true)
		}
		return
	}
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
		key_esc, `q` { a.view = .menu }
		else {}
	}
}

fn (a App) filtered_dhl_presets() []string {
	if a.dhl.cat_i == 0 {
		return dhl_presets
	}
	mut out := []string{}
	for s in dhl_presets {
		hit := match a.dhl.cat_i {
			1 { s.contains('RX_') || s.contains('RXDFE_') || s.contains('IQ_CAPTURE') }
			2 { s.contains('SNIFFER') }
			3 { s.contains('TPC_') || s.contains('TXPWR_') }
			4 { s.contains('TXDFE_') }
			else {
				s.contains('CTRL_') || s.contains('RRM_') || s.contains('RFD_')
					|| s.contains('TX_') || s.contains('CS_') || s.contains('LPATH_')
			}
		}
		if hit {
			out << s
		}
	}
	return if out.len > 0 { out } else { dhl_presets }
}

fn (a App) dhl_inject_cmd() string {
	if a.dhl.arg_str.len > 0 {
		return 'AT+EGMC=1,"dhl_inject_string","${a.dhl.custom_str}",${a.dhl.arg_str}'
	}
	return 'AT+EGMC=1,"dhl_inject_string","${a.dhl.custom_str}"'
}

fn (mut a App) render_dhl_inject(mut sb strings.Builder) {
	a.draw_chrome(mut sb, 'dhl / nl1 inject', 'up/down field  tab cat  lr preset  enter send  esc menu')
	list := a.filtered_dhl_presets()
	if a.dhl.preset_i >= list.len {
		a.dhl.preset_i = 0
	}
	a.line(mut sb, ' \x1b[1mDHL / NL1 Inject\x1b[0m  cat: [${dhl_cats[a.dhl.cat_i]}]  (${a.dhl.preset_i + 1}/${list.len})')
	a.hr(mut sb)
	rows := [
		' preset   : < ${list[a.dhl.preset_i]} >',
		' string   : ${a.dhl.custom_str}_',
		' arg/val  : ${a.dhl.arg_str}_',
	]
	a.draw_fields(mut sb, rows, a.dhl.field)
	a.hr(mut sb)
	a.line(mut sb, ' \x1b[2mcmd: ${a.dhl_inject_cmd()}\x1b[0m')
	a.line(mut sb, ' \x1b[2m(preset row) [o] query  [d] dump  [w] save\x1b[0m')
	a.draw_tail_log(mut sb, a.log_lines, 14, true)
}

fn (mut a App) handle_dhl_inject_key(k int) {
	list := a.filtered_dhl_presets()
	match k {
		key_esc {
			a.view = .menu
			return
		}
		key_tab {
			a.dhl.cat_i = wrap_idx(a.dhl.cat_i, 1, dhl_cats.len)
			a.dhl.preset_i = 0
			new_list := a.filtered_dhl_presets()
			a.dhl.custom_str = new_list[0]
			return
		}
		key_up {
			a.dhl.field = wrap_idx(a.dhl.field, -1, 3)
			return
		}
		key_down {
			a.dhl.field = wrap_idx(a.dhl.field, 1, 3)
			return
		}
		key_enter {
			a.log_send(a.dhl_inject_cmd(), 2000)
			return
		}
		else {}
	}
	if a.dhl.field == 1 {
		a.dhl.custom_str = edit_text(a.dhl.custom_str, k, 64, false)
		return
	}
	if a.dhl.field == 2 {
		a.dhl.arg_str = edit_text(a.dhl.arg_str, k, 24, false)
		return
	}
	match k {
		key_left, key_right {
			d := if k == key_left { -1 } else { 1 }
			a.dhl.preset_i = wrap_idx(a.dhl.preset_i, d, list.len)
			a.dhl.custom_str = list[a.dhl.preset_i]
		}
		`y`, `Y` { a.log_send(a.dhl_inject_cmd(), 2000) }
		`o`, `O` { a.log_send('AT+EGMC=0,"dhl_inject_string"', 1500) }
		`d`, `D` { a.log_send('AT+EGMC=1,"dhl_ondemand_dump",1', 2000) }
		`w`, `W` { a.export_lines('dhl_inject', a.log_lines) }
		`q` { a.view = .menu }
		else {}
	}
}

fn (mut a App) render_console(mut sb strings.Builder) {
	urc_s := if a.con_urc { 'shown' } else { 'hidden' }
	subtitle := if a.modem.platform == .qcom { 'qcom at' } else { 'at console' }
	footer := if a.modem.platform == .qcom {
		if a.modem.ports.len > 1 {
			'enter send  up/down hist  tab port  ^u urc:${urc_s}  esc quit'
		} else {
			'enter send  up/down hist  tab urc:${urc_s}  esc quit'
		}
	} else {
		'enter send  up/down history  tab urc:${urc_s}  esc menu'
	}
	a.draw_chrome(mut sb, subtitle, footer)
	a.draw_tail_log(mut sb, a.con_log, 6, false)
	sb.write_string('\x1b[${a.rows - 2};1H')
	a.hr(mut sb)
	sb.write_string('\x1b[${a.rows - 1};1H')
	sb.write_string(clip(' at> ${a.con_input}_', a.cols))
}

fn (mut a App) handle_console_key(k int) {
	match k {
		key_esc {
			if a.modem.platform == .qcom {
				a.running = false
			} else {
				a.view = .menu
			}
		}
		key_tab {
			if a.modem.platform == .qcom && a.modem.ports.len > 1 {
				next := wrap_idx(a.modem.port_idx, 1, a.modem.ports.len)
				if a.modem.open_port(next) {
					a.con_log << 'port -> ${a.modem.port_name()}'
					a.status_msg = 'port ${a.modem.port_name()}'
				} else {
					a.status_msg = 'open fail ${a.modem.port_name()}'
				}
			} else {
				a.con_urc = !a.con_urc
			}
		}
		21 { a.con_urc = !a.con_urc }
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
				st := cmd_status(r.ok, r.timed_out)
				a.con_log << '> ${cmd}  [${st} ${r.elapsed}ms]'
				for l in r.lines {
					a.con_log << '  ${l}'
				}
				if r.err_msg.len > 0 {
					a.con_log << '  ! ${r.err_msg}'
				}
			}
		}
		else { a.con_input = edit_text(a.con_input, k, 120, false) }
	}
}

fn (mut a App) render_reset(mut sb strings.Builder) {
	a.draw_chrome(mut sb, 'reset modem', 'y confirm  n/esc cancel')
	a.line(mut sb, ' \x1b[1mReset modem via AT+CFUN=1,1?\x1b[0m')
	a.hr(mut sb)
	a.line(mut sb, ' Target port : ${a.modem.port_path()}')
	a.line(mut sb, ' Cellular link restarts (~5s).')
}

fn (mut a App) handle_reset_key(k int) {
	match k {
		`y`, `Y` {
			a.modem.send('AT+CFUN=1,1', 2500, false)
			a.modem.close()
			a.status_msg = 'AT+CFUN=1,1 sent'
			a.view = .menu
		}
		`n`, `N`, key_esc, `q` { a.view = .menu }
		else {}
	}
}

fn (mut a App) render() {
	a.update_size()
	mut sb := strings.new_builder(2048)
	match a.view {
		.preflight { a.render_preflight(mut sb) }
		.menu { a.render_menu(mut sb) }
		.rf_live { a.render_rf_live(mut sb) }
		.diag { a.render_diag(mut sb) }
		.rf_scan { a.render_rf_scan(mut sb) }
		.chlock { a.render_chlock(mut sb) }
		.net_ctrl { a.render_net_ctrl(mut sb) }
		.antenna { a.render_antenna(mut sb) }
		.force_tx { a.render_force_tx(mut sb) }
		.band_5g { a.render_band_5g(mut sb) }
		.band_select { a.render_band_select(mut sb) }
		.rx_mimo { a.render_rx_mimo(mut sb) }
		.egmc_ctrl { a.render_egmc_ctrl(mut sb) }
		.ims_pdn { a.render_ims_pdn(mut sb) }
		.sbp_sim { a.render_sbp_sim(mut sb) }
		.pwr_misc { a.render_pwr_misc(mut sb) }
		.tpc_ctrl { a.render_tpc_ctrl(mut sb) }
		.iq_sniffer { a.render_iq_sniffer(mut sb) }
		.probe { a.render_log_view(mut sb, 'device probe', 'r refresh  w save  esc menu') }
		.mipi_cfg { a.render_mipi_cfg(mut sb) }
		.mipi_run { a.render_mipi_run(mut sb) }
		.mipi_dump { a.render_mipi_dump(mut sb) }
		.ant_tuner { a.render_ant_tuner(mut sb) }
		.gsm_tx { a.render_gsm_tx(mut sb) }
		.lte_tx { a.render_tx(mut sb, false) }
		.nr_tx { a.render_tx(mut sb, true) }
		.digrf { a.render_digrf(mut sb) }
		.dhl_inject { a.render_dhl_inject(mut sb) }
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
		a.log_lines << '> AT+CFUN=1,1 -> ${if r.ok { 'OK' } else { 'sent' }}'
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
			a.rf_min = min_i(a.rf_min, pt)
			a.rf_max = max_i(a.rf_max, pt)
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

fn (mut a App) sample_ant_rssi() {
	r1 := a.modem.send('AT+ERXRSSI?', 1000, false)
	mut parts := []string{}
	if r1.lines.len > 0 {
		parts << r1.lines[0]
	}
	if a.ant_target == 1 {
		r2 := a.modem.send('AT+EGMC=0,"NrRssi"', 1000, false)
		if r2.lines.len > 0 {
			parts << r2.lines[0]
		}
	}
	a.ant_rssi = if parts.len > 0 { parts.join(' | ') } else { ok_err(r1.ok) }
}

fn (mut a App) refresh_antenna() {
	key := a.ant_egmc_key()
	r := a.modem.send('AT+EGMC=0,"${key}"', 1500, false)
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
	a.sample_ant_rssi()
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
			a.b5_ca_on = if l.all_after('+ECASW:').trim_space() == '1' { 1 } else { 0 }
		}
	}
	r_hp := a.modem.send('AT+ESBP=7,"SBP_HPUE"', 1200, false)
	for l in r_hp.lines {
		a.b5_info << l
		if l.starts_with('+ESBP:') {
			a.b5_hpue = if l.all_after('+ESBP:').trim_space() == '1' { 1 } else { 0 }
		}
	}
	r_ts := a.modem.send('AT+ETESTSIM?', 1200, false)
	for l in r_ts.lines {
		a.b5_info << l
		if l.starts_with('+ETESTSIM:') {
			a.b5_testsim = if l.all_after('+ETESTSIM:').trim_space() == '1' { 1 } else { 0 }
		}
	}
	a.b5_info << a.modem.send('AT+EPBSE?', 1200, false).lines
	a.b5_info << a.modem.send('AT+EPBSEH?', 1200, false).lines
}

fn (mut a App) run_probe_view() {
	a.log_lines = ['probing ${a.modem.port_name()}...']
	a.view = .probe
	a.render()
	a.sup = a.modem.probe()
	cmds := [
		'AT',
		'AT+EMDVER?',
		'AT+ERXPATH?',
		'AT+EGMC=0,"rx_path"',
		'AT+EGMC=0,"nr_rx_path"',
		'AT+EGMC=0,"rx_mimo_set"',
		'AT+EGMC=0,"query_rf_cal_chksum"',
		'AT+EMMCHLCK?',
		'AT+E5GOPT?',
		'AT+ESBP=7,"SBP_HPUE"',
		'AT+ETESTSIM?',
		'AT+CESQ',
		'AT+ECSQ',
		'AT+CSQ',
	]
	out, _ := a.exec_batch(cmds, 1500, false)
	a.log_lines = out
}

fn (mut a App) run_mipi_scan() {
	a.view = .mipi_run
	a.mipi_devs = []MipiDevice{}
	a.mipi_sel = 0
	a.mipi_done = false
	a.mipi_progress = 'entering offline mode (CFUN=0, EGCMD=53)...'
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

	a.mipi_progress = if aborted { 'aborting; reset...' } else { 'done (${a.mipi_devs.len}); reset...' }
	a.render()
	a.modem.send('AT+CFUN=1,1', 2500, false)
	a.mipi_done = true
	a.mipi_progress = if aborted {
		'aborted (${a.mipi_devs.len}, reset sent)'
	} else {
		'done (${a.mipi_devs.len}, reset sent)'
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
	a.status_msg = if ext { 'reading EXT 0x00..0xFF...' } else { 'reading STD 0x00..0x1F...' }
	a.render()

	a.modem.send('AT+CFUN=0', 2500, false)
	a.modem.send('AT+EGCMD=53', 1500, false)
	mut aborted := false
	for reg := 0; reg < count; reg++ {
		if reg % 8 == 0 {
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
				a.status_msg = 'reading EXT 0x${reg:02X}/0xFF...'
			}
			a.render()
		}
	}
	a.modem.send('AT+CFUN=1,1', 2500, false)
	if ext {
		a.mipi_dump_page = 0
	}
	a.status_msg = if aborted { 'dump aborted (reset sent)' } else { 'dump ok (reset sent)' }
}

fn (mut a App) switch_port() {
	if a.modem.ports.len == 0 {
		a.status_msg = 'no ports'
		return
	}
	a.modem.port_idx = wrap_idx(a.modem.port_idx, 1, a.modem.ports.len)
	a.sup = a.modem.probe()
	a.status_msg = 'port ${a.modem.port_name()}'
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
			`t`, `T` {
				a.poll_thermal()
				a.log_lines << '> thermal -> ${a.tx_thermal}'
			}
			`s`, `S`, key_esc, `q` { a.stop_active_tx(true) }
			else {}
		}
		return
	}

	match k {
		key_up, `k` { a.gsm_field = wrap_idx(a.gsm_field, -1, 4) }
		key_down, `j` { a.gsm_field = wrap_idx(a.gsm_field, 1, 4) }
		key_left, `h`, key_right, `l` {
			d := if k == key_left || k == `h` { -1 } else { 1 }
			match a.gsm_field {
				0 {
					a.gsm_idx = wrap_idx(a.gsm_idx, d, gsm_presets.len)
					a.gsm_pcl = gsm_presets[a.gsm_idx].pcl_max
				}
				1 { a.gsm_pcl = clamp_i(a.gsm_pcl + d, p.pcl_min, p.pcl_max) }
				2 { a.gsm_tsc = clamp_i(a.gsm_tsc + d, 0, 7) }
				else { a.gsm_pat = clamp_i(a.gsm_pat + d, 0, 6) }
			}
		}
		`t`, `T` {
			a.poll_thermal()
			a.log_lines << '> thermal -> ${a.tx_thermal}'
		}
		`y`, `Y` {
			a.log_lines = []string{}
			r0 := a.modem.send('AT+EFUN=0', 2500, false)
			a.log_lines << '> AT+EFUN=0 -> ${ok_err(r0.ok)}'
			r1 := a.modem.send(a.gsm_cmd(), 2500, false)
			a.log_lines << '> GSM TX -> ${ok_err(r1.ok)}'
			for l in r1.lines {
				a.log_lines << '  ${l}'
			}
			if r1.ok {
				a.tx_active = .gsm
			}
			a.poll_thermal()
		}
		key_esc, `q` { a.view = .menu }
		else {}
	}
}

fn (mut a App) handle_tx_key(k int, is_nr bool) {
	active := (is_nr && a.tx_active == .nr) || (!is_nr && a.tx_active == .lte)
	if active {
		match k {
			key_left, `-`, key_right, `+` {
				step := if k == key_left || k == `-` { -5 } else { 5 }
				if is_nr {
					next := clamp_i(a.nr_power + step, -50, 0)
					if next != a.nr_power {
						a.nr_power = next
						r := a.modem.send(a.nr_cmd(), 2000, false)
						a.log_lines << '> power ${a.nr_power} dBm -> ${ok_err(r.ok)}'
					}
				} else {
					next := clamp_i(a.lte_power + step, -50, 0)
					if next != a.lte_power {
						a.lte_power = next
						r := a.modem.send(a.lte_cmd(), 2000, false)
						a.log_lines << '> power ${a.lte_power} dBm -> ${ok_err(r.ok)}'
					}
				}
			}
			`t`, `T` {
				a.poll_thermal()
				a.log_lines << '> thermal -> ${a.tx_thermal}'
			}
			`s`, `S`, key_esc, `q` { a.stop_active_tx(true) }
			else {}
		}
		return
	}

	match k {
		key_up, `k`, key_down, `j` { a.tx_field = 1 - a.tx_field }
		key_left, `h`, key_right, `l` {
			d := if k == key_left || k == `h` { -1 } else { 1 }
			if a.tx_field == 0 {
				if is_nr {
					a.nr_idx = wrap_idx(a.nr_idx, d, nr_presets.len)
				} else {
					a.lte_idx = wrap_idx(a.lte_idx, d, lte_presets.len)
				}
			} else if is_nr {
				a.nr_power = clamp_i(a.nr_power + d * 5, -50, 0)
			} else {
				a.lte_power = clamp_i(a.lte_power + d * 5, -50, 0)
			}
		}
		`t`, `T` {
			a.poll_thermal()
			a.log_lines << '> thermal -> ${a.tx_thermal}'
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
			a.poll_thermal()
		}
		key_esc, `q` { a.view = .menu }
		else {}
	}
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
		.preflight { a.handle_preflight_key(k) }
		.menu { a.handle_menu_key(k) }
		.rf_live { a.handle_rf_live_key(k) }
		.diag { a.handle_diag_key(k) }
		.rf_scan { a.handle_rf_scan_key(k) }
		.chlock { a.handle_chlock_key(k) }
		.net_ctrl { a.handle_net_ctrl_key(k) }
		.antenna { a.handle_antenna_key(k) }
		.force_tx { a.handle_force_tx_key(k) }
		.band_5g { a.handle_band_5g_key(k) }
		.band_select { a.handle_band_select_key(k) }
		.rx_mimo { a.handle_rx_mimo_key(k) }
		.egmc_ctrl { a.handle_egmc_ctrl_key(k) }
		.ims_pdn { a.handle_ims_pdn_key(k) }
		.sbp_sim { a.handle_sbp_sim_key(k) }
		.pwr_misc { a.handle_pwr_misc_key(k) }
		.tpc_ctrl { a.handle_tpc_ctrl_key(k) }
		.iq_sniffer { a.handle_iq_sniffer_key(k) }
		.probe { a.handle_probe_key(k) }
		.mipi_cfg { a.handle_mipi_cfg_key(k) }
		.mipi_run { a.handle_mipi_run_key(k) }
		.mipi_dump { a.handle_mipi_dump_key(k) }
		.ant_tuner { a.handle_ant_tuner_key(k) }
		.gsm_tx { a.handle_gsm_key(k) }
		.lte_tx { a.handle_tx_key(k, false) }
		.nr_tx { a.handle_tx_key(k, true) }
		.digrf { a.handle_digrf_key(k) }
		.dhl_inject { a.handle_dhl_inject_key(k) }
		.console { a.handle_console_key(k) }
		.reset_confirm { a.handle_reset_key(k) }
	}
}

fn print_usage() {
	println('mod_em v${app_version}')
	println('usage: mod_em [-p 1|2|path] [--mtk|--qcom] [--probe] [-v] [-h]')
}

fn run_cli_probe(mut m Modem, custom_port bool) int {
	if m.platform == .qcom {
		notes := if custom_port { m.probe_qcom_single() } else { m.discover_qcom() }
		ok := m.fd >= 0
		m.close()
		println('mod_em v${app_version} probe (qcom)')
		println('uid       : ${C.ms_getuid()}')
		println('ports     : ${m.ports.len}')
		for i, p in m.ports {
			lbl := if i < m.labels.len { m.labels[i] } else { os.base(p) }
			println('port[${i}]   : ${p} (${lbl})')
		}
		for n in notes {
			println('note      : ${n}')
		}
		return if ok { 0 } else { 1 }
	}
	sup := m.probe()
	m.close()
	println('mod_em v${app_version} probe')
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
	mut platform_forced := false
	mut forced_platform := Platform.mtk
	mut custom_port := false
	mut custom_path := ''
	mut req_port_idx := 0

	mut i := 1
	for i < os.args.len {
		arg := os.args[i]
		match arg {
			'-h', '--help' {
				print_usage()
				return
			}
			'-v', '--version' {
				println('mod_em ${app_version}')
				return
			}
			'--probe' { cli_probe = true }
			'--mtk' {
				platform_forced = true
				forced_platform = .mtk
			}
			'--qcom' {
				platform_forced = true
				forced_platform = .qcom
			}
			'-p', '--port' {
				if i + 1 >= os.args.len {
					eprintln('mod_em: missing port')
					exit(2)
				}
				i++
				val := os.args[i]
				if val == '1' {
					req_port_idx = 0
				} else if val == '2' {
					req_port_idx = 1
				} else {
					custom_port = true
					custom_path = val
				}
			}
			else {
				eprintln('mod_em: bad opt ${arg}')
				exit(2)
			}
		}
		i++
	}

	plat := if platform_forced {
		forced_platform
	} else if custom_port && (custom_path.contains('/smd') || custom_path.contains('/at_')) {
		Platform.qcom
	} else if custom_port && custom_path.contains('atci') {
		Platform.mtk
	} else {
		detect_platform()
	}

	app.modem.platform = plat
	if custom_port {
		app.modem.ports = [custom_path]
		app.modem.port_idx = 0
	} else if plat == .mtk && app.modem.ports.len > 0 {
		app.modem.port_idx = req_port_idx % app.modem.ports.len
	}

	if cli_probe {
		exit(run_cli_probe(mut app.modem, custom_port))
	}

	if C.ms_term_enter_raw() != 0 {
		eprintln('mod_em: tty required')
		exit(1)
	}
	defer {
		C.ms_term_exit_raw()
	}

	if plat == .qcom {
		app.view = .console
		app.con_urc = true
		notes := if custom_port { app.modem.probe_qcom_single() } else { app.modem.discover_qcom() }
		if !custom_port && req_port_idx > 0 && req_port_idx < app.modem.ports.len {
			app.modem.open_port(req_port_idx)
		}
		app.con_log << notes
	} else {
		app.sup = app.modem.probe()
	}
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