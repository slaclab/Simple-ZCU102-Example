#-----------------------------------------------------------------------------
# This file is part of the 'Simple-ZCU102-Example'. It is subject to
# the license terms in the LICENSE.txt file found in the top-level directory
# of this distribution and at:
#    https://confluence.slac.stanford.edu/display/ppareg/LICENSE.html.
# No part of the 'Simple-ZCU102-Example', including this file, may be
# copied, modified, propagated, or distributed except according to the terms
# contained in the LICENSE.txt file.
#-----------------------------------------------------------------------------

import rogue
import rogue.interfaces.stream as stream

import pyrogue as pr
import pyrogue.interfaces
import pyrogue.protocols
import pyrogue.utilities.prbs

import axi_soc_ultra_plus_core as socCore
import simple_zcu102_example   as socDev

rogue.Version.minVersion('6.5.0')

class Root(pr.Root):
    def __init__(self,
            ip       = '10.0.0.200', # ETH Host Name (or IP address)
            zmqSrvEn = True,  # Flag to include the ZMQ server
            **kwargs):
        super().__init__(**kwargs)

        #################################################################
        if zmqSrvEn:
            self.zmqServer = pyrogue.interfaces.ZmqServer(root=self, addr='127.0.0.1', port=0)
            self.addInterface(self.zmqServer)

        #################################################################

        #-----------------------------------------------------------------------------

        # Start a TCP Bridge Client, Connect remote server at 'ethReg' ports 9000 & 9001.
        self.tcpMemBase = rogue.interfaces.memory.TcpClient(ip,9000)

        # DMA[lane=0][TDEST=0] = ports 10000 & 10001
        self.dataStream = stream.TcpClient(ip,10000)

        # DMA[lane=1][TDEST=0] = ports 10512 & 10513
        self.xvcStream = stream.TcpClient(ip,10512)

        # Create (Xilinx Virtual Cable) XVC on localhost
        self.xvc = rogue.protocols.xilinx.Xvc( 2542 )
        self.addProtocol( self.xvc )

        # Connect DMA[lane=1][TDEST=0] to XVC
        self.xvcStream == self.xvc

        # PGPv4 SFP lane i: DMA[lane=2+i][TDEST=vc] = ports 10000+512*(2+i)+2*vc
        # VC0 of every lane is connected to the SW PRBS TX/RX pair below
        self.pgpStream = [
            stream.TcpClient(ip, 10000 + 512*(socDev.PGP4_SFP_DMA_LANE_BASE+i))
            for i in range(socDev.PGP4_SFP_NUM_LANES)
        ]

        #-----------------------------------------------------------------------------

        # Added the device
        self.add(socCore.AxiSocCore(
            memBase      = self.tcpMemBase,
            offset       = 0x04_0000_0000,
            numDmaLanes  = socDev.PGP4_SFP_DMA_LANE_BASE + socDev.PGP4_SFP_NUM_LANES, # must match DMA_SIZE_C
        ))

        self.add(socDev.Application(
            memBase = self.tcpMemBase,
            offset  = 0x04_8000_0000,
            expand  = True,
        ))

        #-----------------------------------------------------------------------------

        self.prbsRx    = pr.utilities.prbs.PrbsRx(
            width        = 128,
            checkPayload = True,
            expand       = True,
        )
        self.dataStream >> self.prbsRx
        self.add(self.prbsRx)

        self.prbTx = pr.utilities.prbs.PrbsTx(
            width   = 128,
            expand  = True,
        )
        self.prbTx >> self.dataStream
        self.add(self.prbTx)

        #-----------------------------------------------------------------------------

        # SW PRBS TX/RX pair on VC0 of every PGPv4 SFP lane (fibre loopback test)
        self.pgpPrbsRx = []
        self.pgpPrbsTx = []
        for i in range(socDev.PGP4_SFP_NUM_LANES):

            prbsRx = pr.utilities.prbs.PrbsRx(
                name         = f'PgpSwPrbsRx[{i}]',
                width        = 128,
                checkPayload = True,
                expand       = False,
            )
            self.pgpStream[i] >> prbsRx
            self.add(prbsRx)
            self.pgpPrbsRx.append(prbsRx)

            prbsTx = pr.utilities.prbs.PrbsTx(
                name   = f'PgpSwPrbsTx[{i}]',
                width  = 128,
                expand = False,
            )
            prbsTx >> self.pgpStream[i]
            self.add(prbsTx)
            self.pgpPrbsTx.append(prbsTx)

        #-----------------------------------------------------------------------------

    # LineRateGbps is a LocalVariable, so it is written once the root has started
    def start(self):
        super().start()
        for i in range(socDev.PGP4_SFP_NUM_LANES):
            self.Application.Pgp4Sfp.PgpGtDrp[i].EyeScan.LineRateGbps.set(socDev.PGP4_SFP_LINE_RATE_GBPS)
