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

import surf.protocols.ssi as ssi

from simple_zcu102_example._Pgp4Sfp import Pgp4Sfp

class Application(pr.Device):
    def __init__(self,**kwargs):
        super().__init__(**kwargs)

        self.add(ssi.SsiPrbsTx(
            offset     = 0x0_0000,
            clock_freq = 250e6, # DMA clock being used
            expand     = True,
        ))

        self.add(ssi.SsiPrbsRx(
            offset  = 0x1_0000,
            expand  = True,
        ))

        # PGPv4 links on the four SFP cages (Application.vhd PGP_C window)
        self.add(Pgp4Sfp(
            offset = 0x10_0000,
            expand = True,
        ))
