# Simple-ZCU102-Example

Reference application for the SLAC SoC platform on the Xilinx ZCU102 evaluation board (`xczu9eg-ffvb1156-2-e`).

**Application docs:** https://slaclab.github.io/Simple-ZCU102-Example/

**Shared workflow docs (clone, FW build, Yocto, SD card, Rogue install/launch, remote bitstream update):** https://slaclab.github.io/axi-soc-ultra-plus-core/

## Board-specific deltas

- **Target directory:** `firmware/targets/SimpleZcu102Example/`
- **Default DHCP IP convention:** `10.0.0.10` (used in remote-update and GUI launch examples on the docs site)
- **Board:** Xilinx ZCU102 evaluation board; FPGA part: `XCZU9EG-FFVB1156-2-E`; firmware version: `v4.2.0.0` (`PRJ_VERSION = 0x04020000`)
- **Conda env (SLAC AFS):** `rogue_v6.15.0`
- **ZCU102-specific Yocto notes:** `BuildYoctoProject` starts the rogue TCP bridge with 6 DMA lanes and 4 TDEST per lane (see the DMA lane map below).
- **SD boot mode:** `Mode SW6 [4:1] = 1110` (switch OFF = 1 = High; ON = 0 = Low).

## PGPv4 SFP lanes

Each of the four SFP cages (bank 230 GTH quad, `SFP0..SFP3`) carries one PGPv4 link at 10.3125 Gbps with 4 virtual channels: `firmware/shared/rtl/Pgp4SfpWrapper.vhd`, built on `surf.Pgp4GthUsWrapper`, with the DMA-side TX/RX paths `PgpLaneTx.vhd`/`PgpLaneRx.vhd` adapted from [pgp-pcie-apps](https://github.com/slaclab/pgp-pcie-apps).

- **Reference clock:** `USER_MGT_SI570_CLOCK2`, the Si570 on `MGTREFCLK0_230` (`userGtClkP/N[1]`), assumed at its 156.25 MHz factory default. The `Pgp3GthUsIp10G` GT core shared by PGPv3 and PGPv4 needs a 156.25 MHz QPLL0 reference. The Si5328 output on `MGTREFCLK1_230` is not used because it has to be programmed first.
- **Stable/DRP clock:** the 156.25 MHz XVC MMCM output, the frequency the GT core was generated with (`FREERUN_FREQUENCY`), so the GT reset timers and the DRP (eye scan) clock run at the intended rate.
- **SFP TX disable:** driven low, the transmitters are enabled.
- **DMA lane map** (`DMA_SIZE_C = 6`; on the PGP lanes `TDEST` is the virtual channel):

| DMA lane | Function | Rogue TCP stream port (`10000 + 512*lane + 2*tdest`) |
|---|---|---|
| 0 | PRBS (`SsiPrbsTx`/`SsiPrbsRx`) | 10000 |
| 1 | XVC | 10512 |
| 2 | PGPv4 SFP0 | 11024 + 2*vc |
| 3 | PGPv4 SFP1 | 11536 + 2*vc |
| 4 | PGPv4 SFP2 | 12048 + 2*vc |
| 5 | PGPv4 SFP3 | 12560 + 2*vc |

- **Register map:** the PGP block is at `Application + 0x10_0000` (`Application` is at `0x8000_0000` of the PS address space); the PyRogue mirror is `Pgp4Sfp` in `firmware/python/simple_zcu102_example/_Pgp4Sfp.py`:

| Offset in the PGP block | Device |
|---|---|
| `0x0_0000 + lane*0x2000` | `Lane[lane]` (`surf.protocols.pgp.Pgp4AxiL`) |
| `0x0_1000 + lane*0x2000` | `PgpGtDrp[lane]` (`surf.xilinx.Gthe4Channel`, with the `EyeScan` child) |
| `0x0_8000` | `PgpQpllDrp` (`surf.xilinx.Gthe4Common`) |
| `0x1_0000 + lane*0x1000` | `PgpTxAxisMon[lane]` (`surf.axi.AxiStreamMonAxiL`) |
| `0x2_0000 + lane*0x1000` | `PgpRxAxisMon[lane]` (`surf.axi.AxiStreamMonAxiL`) |

The Rogue root adds a software PRBS TX/RX pair (`PgpSwPrbsTx[lane]`, `PgpSwPrbsRx[lane]`) on VC0 of every lane for a fibre loopback test.

## Eye scan

`software/scripts/PgpEyeScan.py` runs the surf statistical eye scan (`surf.xilinx.eyescan`) on the PGPv4 receivers. `--lanes` defaults to `0-3` and `--lineRate` to 10.3125 Gb/s:

```bash
python software/scripts/PgpEyeScan.py --ip 10.0.0.10 --mode Status
python software/scripts/PgpEyeScan.py --ip 10.0.0.10 --mode Margin --lanes 0-3 --outDir /tmp/eyescan
```

Modes: `Status` (read only), `Probe`, `Bathtub`, `Eye` and `Margin`. See `python/surf/xilinx/README.md` in surf for the other arguments and the output files.

The eye scan on the UltraScale+ GTH needs fixes that are not in a surf release yet (slaclab/surf#1584, ten-word mask arrays and the forced eye-scan clock phase). The `surf` submodule therefore points at commit `1dfa4df8` of the surf branch `fix/gthe4-eyescan-layout-and-clock-phase` as a placeholder; move it to the surf release that carries #1584 once it is tagged.
