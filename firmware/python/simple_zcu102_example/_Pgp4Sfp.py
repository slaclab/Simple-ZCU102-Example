#-----------------------------------------------------------------------------
# This file is part of the 'Simple-ZCU102-Example'. It is subject to
# the license terms in the LICENSE.txt file found in the top-level directory
# of this distribution and at:
#    https://confluence.slac.stanford.edu/display/ppareg/LICENSE.html.
# No part of the 'Simple-ZCU102-Example', including this file, may be
# copied, modified, propagated, or distributed except according to the terms
# contained in the LICENSE.txt file.
#-----------------------------------------------------------------------------

import pyrogue as pr

import surf.axi           as axi
import surf.protocols.pgp as pgp
import surf.xilinx        as xil

# Mirror of firmware/shared/rtl/Pgp4SfpWrapper.vhd
PGP4_SFP_NUM_LANES      = 4        # one PGPv4 lane per SFP cage
PGP4_SFP_NUM_VC         = 4        # NUM_VC_G: TDEST = virtual channel on the DMA lane
PGP4_SFP_LINE_RATE_GBPS = 10.3125  # RATE_G = "10.3125Gbps"
PGP4_SFP_DMA_LANE_BASE  = 2        # PGP lane i is DMA lane 2+i (DMA lanes 0 and 1 are PRBS and XVC)

class Pgp4Sfp(pr.Device):
    """PGPv4 links on the four ZCU102 SFP cages (firmware/shared/rtl/Pgp4SfpWrapper.vhd).

    Address map relative to this device:
      0x0_0000 + lane*0x2000  Lane[lane]          Pgp4AxiL of the lane (Ctrl, RxStatus, TxStatus)
      0x0_1000 + lane*0x2000  PgpGtDrp[lane]      GTHE4_CHANNEL DRP of the lane, with the EyeScan child
      0x0_8000                PgpQpllDrp          GTHE4_COMMON DRP of the quad (QPLL)
      0x1_0000 + lane*0x1000  PgpTxAxisMon[lane]  stream monitor of the PGP TX virtual channels
      0x2_0000 + lane*0x1000  PgpRxAxisMon[lane]  stream monitor of the PGP RX virtual channels
    """
    def __init__(self, **kwargs):
        super().__init__(**kwargs)

        for lane in range(PGP4_SFP_NUM_LANES):
            laneBase = lane*0x2000

            laneDev = pgp.Pgp4AxiL(
                name    = f'Lane[{lane}]',
                offset  = laneBase,
                numVc   = PGP4_SFP_NUM_VC,
                writeEn = True,
                expand  = False,
            )
            self.add(laneDev)

            gt = xil.Gthe4Channel(
                name    = f'PgpGtDrp[{lane}]',
                offset  = laneBase + 0x1000,
                eyeScan = True,
                expand  = False,
            )
            self.add(gt)

            # The eye scan pulses the PGP RX reset to bring its sampler alive
            pgp.Pgp4EyeScanLink.connectRxReset(gt, laneDev)

            self.add(axi.AxiStreamMonAxiL(
                name        = f'PgpTxAxisMon[{lane}]',
                offset      = 0x1_0000 + lane*0x1000,
                numberLanes = PGP4_SFP_NUM_VC,
                expand      = False,
            ))

            self.add(axi.AxiStreamMonAxiL(
                name        = f'PgpRxAxisMon[{lane}]',
                offset      = 0x2_0000 + lane*0x1000,
                numberLanes = PGP4_SFP_NUM_VC,
                expand      = False,
            ))

        # QPLL DRP: slot NUM_LANES_G of the Pgp4GthUsWrapper crossbar (8 kB slots)
        self.add(xil.Gthe4Common(
            name   = 'PgpQpllDrp',
            offset = PGP4_SFP_NUM_LANES*0x2000,
            expand = False,
        ))
