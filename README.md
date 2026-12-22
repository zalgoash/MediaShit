# mod_them

Interactive TUI for MediaTek(stable)/Qcom(not fully tested) ATCI RF diagnostics, band/antenna control, MIPI RFFE scans, and test-mode TX on rooted Android, needs a TTY unless run with `--probe`.

[![License: MPL 2.0](https://img.shields.io/badge/License-MPL_2.0-0060DF?style=flat&logo=mozilla&logoColor=white&labelColor=202124)](https://opensource.org/licenses/MPL-2.0)

## Usage

```sh
mod_em [options]
```

- `-p, --port <1|2|path>` - ATCI device path or index (default: `/dev/radio/atci1`).
- `--probe` - run non-interactive probe and exit (`0` if AT responds, `1` otherwise).
- `-v, --version` - print version.
- `-h, --help` - print help.

Exports (`w`) save to `/sdcard/mod_em_<tag>_<unix_ts>.txt`.

## Global Keys

- `up`/`down` or `j`/`k` - move/scroll; `left`/`right` or `h`/`l` - change value/tab.
- `tab` - switch ATCI port (preflight/menu/RF monitor) or cycle tabs/categories/URC.
- `esc` / `q` - back or exit; `ctrl-c` - stop active TX (with `AT+CFUN=1,1`) and exit.

## Views

Starts on preflight (`uid`, `atci1`/`atci2`, AT ping, `ERXPATH`, `EGMC`, `rx_path`, `EMMCHLCK`, `E5GOPT`, `CESQ`/`ECELL`). Tags match menu risk levels.

- `safe`
  - Live RF monitor - 1s polling, RSRP/RSCP/RSRQ/RSSI bars, history plot, `AT+ECELL` (`space` pause, `r` sample).
  - Extended diag (beta, can freeze ATCI) - 7 tabs (`RF/CA`, `EGMC`, `Net/Reg`, `IMS/PDN`, `SIM/SBP`, `Pwr/L1`, `Syntax`), `r` refresh, `w` save.
  - RF scan & neighbor cells - `ECELL`/`ENBR`, `ECAINFO`/`ELTEBWINFO`, `ERFSCAN`, `ERXRSSI`/`ETXPWR` (`1-4` jump).
  - IMS / VoLTE / PDN inspector - status tabs plus toggles (`EIMSVOLTE`, `EIMSPS`, `EHVOLTE`, `EIMSROAM`).
  - Power / Thermal / L1 misc - read thermal/LCE/eDRX/PWM/latency, set `EFD`, `EUEDRX=7`, `ESLP`.
  - Probe device - batch capability check (`r` refresh, `w` save).
- `config`
  - Channel lock - `AT+EMMCHLCK` for LTE/NR/UMTS/GSM (`y` lock, `u` unlock, `r` `CFUN=1,1`).
  - RAT / Mode / FastDormancy - `ERAT`, `EEMODE`, `EGTYPE`, `EFD`, `ECAMP`, `EDRAT`.
  - Antenna RX control - `EGMC` `rx_path` / `nr_rx_path` 2Rx/4Rx masks plus `ERXRSSI`/`NrRssi`.
  - Force TX ant (TAS) - `AT+ETXANT`, `NrForceTxRx`, `lte_tdd_tx_rx` (`By RAT` writes NVRAM on non-NR RATs).
  - 5G / CA / Bands / TestSIM - `E5GOPT`, `ECASW`, `SBP_HPUE`, `ETESTSIM`; `b` band masks (`EPBSE`/`EPBSEH`, `o` only, `a` all, `d` initial, `R` reboot), `m` RX MIMO (`rx_mimo_set`).
  - EGMC feature explorer - preset/custom keys (`enter` query, `]` write, `w` save).
  - SBP / Cfg / SIM & Lock - query `ESBP`/`ECFGGET`/`EPVSGET`, write `AT+ESBP=5`, inspect SIM/lock.
- `exp`
  - TPC & TX power control - `NL1_TPC_*`, `NL1_TXPWR_*` via `dhl_inject_string` plus `ETXPWR`/`EMAXPWR`/`EPWM`.
  - IQ capture & Sniffer setup - `NL1_RXDFE_*` IQ dump, conditional PCI capture, C-RNTI sniffer, `NL1_TXDFE_DUMP_*` + `dhl_ondemand_dump`.
  - DHL / NL1 inject helper - categorized `NL1_*` presets (`tab` category, `o` query, `d` dump, `w` save).
- `offline`
  - MIPI RFFE bus scan - `CFUN=0 -> EGCMD=53 -> AT+ERFTX=12,0,0,... -> CFUN=1,1` on ports `0..3`, USID `0..15`; `d` dump STD `0x00..0x1F`, `e` EXT `0x00..0xFF`, `w` save.
  - Antenna tuner - DAT (`AT+ERFIDX=0,<idx|-1>`) and read-only BPI read (`AT+ERFTX=12,1,0`).
  - GSM 2G TX - `AT+ERFTX=2,1,...` (`y` start, lr step PCL, `t` thermal, `s`/`esc` stop + reset).
  - LTE / NR single-tone TX - `AT+ERFTX=6,0,2,...` / `EGMC NrForcedTx` (`-50..0 dBm`, `t` thermal, `s`/`esc` stop + reset).
  - DigRF loopback - `AT+EGCMD=4896,1,"04"` start / `"05"` stop.
  - Reset modem - confirms `AT+CFUN=1,1`.
- `direct`
  - Raw AT console - command history (`up`/`down`), URC toggle (`tab`).

## Notes

- Enable Airplane Mode before offline scans, BPI reads, or TX tests; those flows issue `CFUN=0`/`EFUN=0` and reset the modem with `AT+CFUN=1,1` on completion or stop.
- Band select refuses to save an empty mask for any RAT that currently has enabled bands.
- Normal exit (`q`/`esc` from menu) stops active TX without sending `AT+CFUN=1,1`; `ctrl-c` stops TX and resets the modem.