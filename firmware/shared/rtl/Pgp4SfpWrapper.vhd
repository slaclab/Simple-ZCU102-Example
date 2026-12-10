-------------------------------------------------------------------------------
-- Company    : SLAC National Accelerator Laboratory
-------------------------------------------------------------------------------
-- Description: PGPv4 links on the four ZCU102 SFP cages (bank 230 GTH quad)
--
-- One surf.Pgp4GthUsWrapper carries the four lanes on a shared QPLL0 that is
-- referenced by the 156.25 MHz Si570 clock on MGTREFCLK0_230. The lane rate
-- is RATE_G (10.3125 Gbps by default): the Pgp3GthUsIp10G GT core shared by
-- PGPv3 and PGPv4 was generated for a 156.25 MHz QPLL0 reference clock and a
-- 156.25 MHz free-running clock, so stableClk must be 156.25 MHz as well
-- (it is also the GT DRP clock used by the eye scan).
--
-- Every lane has a DMA-side TX/RX path (PgpLaneTx/PgpLaneRx) that resizes
-- between DMA_AXIS_CONFIG_G and the 64-bit PGP4 stream and maps TDEST to the
-- virtual channel, plus an AXI stream monitor on each direction.
--
-- AXI-Lite address map (offsets from AXIL_BASE_ADDR_G, mirrored by
-- firmware/python/simple_zcu102_example/_Pgp4Sfp.py):
--    0x0_0000 + lane*0x2000 : Pgp4AxiL of the lane (Ctrl, RxStatus, TxStatus)
--    0x0_1000 + lane*0x2000 : GTHE4_CHANNEL DRP of the lane (eye scan)
--    0x0_8000               : GTHE4_COMMON DRP (QPLL)
--    0x1_0000 + lane*0x1000 : PGP TX stream monitor of the lane
--    0x2_0000 + lane*0x1000 : PGP RX stream monitor of the lane
-------------------------------------------------------------------------------
-- This file is part of 'Simple-ZCU102-Example'.
-- It is subject to the license terms in the LICENSE.txt file found in the
-- top-level directory of this distribution and at:
--    https://confluence.slac.stanford.edu/display/ppareg/LICENSE.html.
-- No part of 'Simple-ZCU102-Example', including this file,
-- may be copied, modified, propagated, or distributed except according to
-- the terms contained in the LICENSE.txt file.
-------------------------------------------------------------------------------

library ieee;
use ieee.std_logic_1164.all;
use ieee.std_logic_unsigned.all;

library surf;
use surf.StdRtlPkg.all;
use surf.AxiLitePkg.all;
use surf.AxiStreamPkg.all;
use surf.Pgp4Pkg.all;

entity Pgp4SfpWrapper is
   generic (
      TPD_G             : time             := 1 ns;
      NUM_VC_G          : positive         := 4;
      RATE_G            : string           := "10.3125Gbps";  -- or "6.25Gbps" or "3.125Gbps"
      DMA_AXIS_CONFIG_G : AxiStreamConfigType;
      AXIL_BASE_ADDR_G  : slv(31 downto 0) := (others => '0'));
   port (
      -- SFP GT Serial Ports (SFP0..SFP3)
      sfpGtTxP        : out slv(3 downto 0);
      sfpGtTxN        : out slv(3 downto 0);
      sfpGtRxP        : in  slv(3 downto 0);
      sfpGtRxN        : in  slv(3 downto 0);
      -- GT Reference Clock (156.25 MHz)
      sfpRefClkP      : in  sl;
      sfpRefClkN      : in  sl;
      -- GT Stable Clock and Reset (156.25 MHz)
      stableClk       : in  sl;
      stableRst       : in  sl;
      -- DMA Interface (dmaClk domain), one DMA lane per SFP, TDEST = virtual channel
      dmaClk          : in  sl;
      dmaRst          : in  sl;
      dmaBuffGrpPause : in  slv(7 downto 0);
      dmaObMasters    : in  AxiStreamMasterArray(3 downto 0);
      dmaObSlaves     : out AxiStreamSlaveArray(3 downto 0);
      dmaIbMasters    : out AxiStreamMasterArray(3 downto 0);
      dmaIbSlaves     : in  AxiStreamSlaveArray(3 downto 0);
      -- AXI-Lite Interface (axilClk domain)
      axilClk         : in  sl;
      axilRst         : in  sl;
      axilReadMaster  : in  AxiLiteReadMasterType;
      axilReadSlave   : out AxiLiteReadSlaveType;
      axilWriteMaster : in  AxiLiteWriteMasterType;
      axilWriteSlave  : out AxiLiteWriteSlaveType);
end Pgp4SfpWrapper;

architecture mapping of Pgp4SfpWrapper is

   -- One lane per SFP cage
   constant NUM_LANES_C : positive := 4;

   -- stableClk frequency: fixed by the GT IP core (FREERUN_FREQUENCY = 156.25 MHz)
   constant STABLE_CLK_FREQ_C : real := 156.25E+6;

   -- PGP user clock frequency (line rate / 66 for 64b66b), used by the stream monitors
   constant PGP_CLK_FREQ_C : real :=
      ite(RATE_G = "10.3125Gbps", 10.3125E+9/66.0,
          ite(RATE_G = "6.25Gbps", 6.25E+9/66.0,
              3.125E+9/66.0));

   -- AXI-Lite crossbar: the PGP wrapper, then one TX and one RX stream monitor per lane
   constant PGP_INDEX_C        : natural  := 0;
   constant TX_MON_INDEX_C     : natural  := 1;                -- + lane
   constant RX_MON_INDEX_C     : natural  := 1 + NUM_LANES_C;  -- + lane
   constant NUM_AXIL_MASTERS_C : positive := 1 + 2*NUM_LANES_C;

   function axilConfig return AxiLiteCrossbarMasterConfigArray is
      variable retVar : AxiLiteCrossbarMasterConfigArray(NUM_AXIL_MASTERS_C-1 downto 0);
   begin
      -- Pgp4GthUsWrapper: lane i at +i*0x2000 (Pgp4AxiL +0x0000, GT DRP +0x1000), QPLL DRP at +0x8000
      retVar(PGP_INDEX_C).baseAddr     := AXIL_BASE_ADDR_G;
      retVar(PGP_INDEX_C).addrBits     := 16;
      retVar(PGP_INDEX_C).connectivity := x"FFFF";
      for i in 0 to NUM_LANES_C-1 loop
         retVar(TX_MON_INDEX_C+i).baseAddr     := AXIL_BASE_ADDR_G + x"0001_0000" + toSlv(i*4096, 32);
         retVar(TX_MON_INDEX_C+i).addrBits     := 12;
         retVar(TX_MON_INDEX_C+i).connectivity := x"FFFF";
         retVar(RX_MON_INDEX_C+i).baseAddr     := AXIL_BASE_ADDR_G + x"0002_0000" + toSlv(i*4096, 32);
         retVar(RX_MON_INDEX_C+i).addrBits     := 12;
         retVar(RX_MON_INDEX_C+i).connectivity := x"FFFF";
      end loop;
      return retVar;
   end function axilConfig;

   constant AXIL_CONFIG_C : AxiLiteCrossbarMasterConfigArray(NUM_AXIL_MASTERS_C-1 downto 0) := axilConfig;

   -- The RX stream monitors only observe the PGP RX masters (no back pressure path)
   constant RX_MON_SLAVES_C : AxiStreamSlaveArray(NUM_VC_G-1 downto 0) := (others => AXI_STREAM_SLAVE_FORCE_C);

   signal stableReadMaster  : AxiLiteReadMasterType;
   signal stableReadSlave   : AxiLiteReadSlaveType;
   signal stableWriteMaster : AxiLiteWriteMasterType;
   signal stableWriteSlave  : AxiLiteWriteSlaveType;

   signal axilReadMasters  : AxiLiteReadMasterArray(NUM_AXIL_MASTERS_C-1 downto 0);
   signal axilReadSlaves   : AxiLiteReadSlaveArray(NUM_AXIL_MASTERS_C-1 downto 0)  := (others => AXI_LITE_READ_SLAVE_EMPTY_DECERR_C);
   signal axilWriteMasters : AxiLiteWriteMasterArray(NUM_AXIL_MASTERS_C-1 downto 0);
   signal axilWriteSlaves  : AxiLiteWriteSlaveArray(NUM_AXIL_MASTERS_C-1 downto 0) := (others => AXI_LITE_WRITE_SLAVE_EMPTY_DECERR_C);

   signal pgpClk    : slv(NUM_LANES_C-1 downto 0);
   signal pgpClkRst : slv(NUM_LANES_C-1 downto 0);
   signal pgpRxIn   : Pgp4RxInArray(NUM_LANES_C-1 downto 0) := (others => PGP4_RX_IN_INIT_C);
   signal pgpRxOut  : Pgp4RxOutArray(NUM_LANES_C-1 downto 0);
   signal pgpTxIn   : Pgp4TxInArray(NUM_LANES_C-1 downto 0) := (others => PGP4_TX_IN_INIT_C);
   signal pgpTxOut  : Pgp4TxOutArray(NUM_LANES_C-1 downto 0);

   signal pgpTxMasters : AxiStreamMasterArray((NUM_LANES_C*NUM_VC_G)-1 downto 0);
   signal pgpTxSlaves  : AxiStreamSlaveArray((NUM_LANES_C*NUM_VC_G)-1 downto 0);
   signal pgpRxMasters : AxiStreamMasterArray((NUM_LANES_C*NUM_VC_G)-1 downto 0);
   signal pgpRxCtrl    : AxiStreamCtrlArray((NUM_LANES_C*NUM_VC_G)-1 downto 0);

begin

   ---------------------------------------------
   -- AXI-Lite: axilClk domain to stableClk domain
   ---------------------------------------------
   U_AxiLiteAsync : entity surf.AxiLiteAsync
      generic map (
         TPD_G           => TPD_G,
         COMMON_CLK_G    => false,
         NUM_ADDR_BITS_G => 32)
      port map (
         -- Slave Interface
         sAxiClk         => axilClk,
         sAxiClkRst      => axilRst,
         sAxiReadMaster  => axilReadMaster,
         sAxiReadSlave   => axilReadSlave,
         sAxiWriteMaster => axilWriteMaster,
         sAxiWriteSlave  => axilWriteSlave,
         -- Master Interface
         mAxiClk         => stableClk,
         mAxiClkRst      => stableRst,
         mAxiReadMaster  => stableReadMaster,
         mAxiReadSlave   => stableReadSlave,
         mAxiWriteMaster => stableWriteMaster,
         mAxiWriteSlave  => stableWriteSlave);

   ---------------------
   -- AXI-Lite Crossbar
   ---------------------
   U_XBAR : entity surf.AxiLiteCrossbar
      generic map (
         TPD_G              => TPD_G,
         NUM_SLAVE_SLOTS_G  => 1,
         NUM_MASTER_SLOTS_G => NUM_AXIL_MASTERS_C,
         MASTERS_CONFIG_G   => AXIL_CONFIG_C)
      port map (
         axiClk              => stableClk,
         axiClkRst           => stableRst,
         sAxiWriteMasters(0) => stableWriteMaster,
         sAxiWriteSlaves(0)  => stableWriteSlave,
         sAxiReadMasters(0)  => stableReadMaster,
         sAxiReadSlaves(0)   => stableReadSlave,
         mAxiWriteMasters    => axilWriteMasters,
         mAxiWriteSlaves     => axilWriteSlaves,
         mAxiReadMasters     => axilReadMasters,
         mAxiReadSlaves      => axilReadSlaves);

   ------------------------------------------------------------
   -- PGPv4 GTH wrapper: four lanes, shared QPLL0, 156.25 MHz refclk
   ------------------------------------------------------------
   U_Pgp4 : entity surf.Pgp4GthUsWrapper
      generic map (
         TPD_G            => TPD_G,
         NUM_LANES_G      => NUM_LANES_C,
         NUM_VC_G         => NUM_VC_G,
         REFCLK_G         => false,     -- IBUFDS_GTE4 on sfpRefClkP/N inside the wrapper
         RATE_G           => RATE_G,
         EN_PGP_MON_G     => true,      -- Pgp4AxiL at lane+0x0000
         EN_GTH_DRP_G     => true,      -- GTHE4_CHANNEL DRP at lane+0x1000 (eye scan)
         EN_QPLL_DRP_G    => true,      -- GTHE4_COMMON DRP at +0x8000
         AXIL_BASE_ADDR_G => AXIL_CONFIG_C(PGP_INDEX_C).baseAddr,
         AXIL_CLK_FREQ_G  => STABLE_CLK_FREQ_C)
      port map (
         -- Stable Clock and Reset
         stableClk         => stableClk,
         stableRst         => stableRst,
         -- Gt Serial IO
         pgpGtTxP          => sfpGtTxP,
         pgpGtTxN          => sfpGtTxN,
         pgpGtRxP          => sfpGtRxP,
         pgpGtRxN          => sfpGtRxN,
         -- GT Clocking
         pgpRefClkP        => sfpRefClkP,
         pgpRefClkN        => sfpRefClkN,
         pgpRefClkOut      => open,
         pgpRefClkDiv2Bufg => open,
         -- Clocking
         pgpClk            => pgpClk,
         pgpClkRst         => pgpClkRst,
         -- Non VC Rx Signals
         pgpRxIn           => pgpRxIn,
         pgpRxOut          => pgpRxOut,
         -- Non VC Tx Signals
         pgpTxIn           => pgpTxIn,
         pgpTxOut          => pgpTxOut,
         -- Frame Transmit Interface
         pgpTxMasters      => pgpTxMasters,
         pgpTxSlaves       => pgpTxSlaves,
         -- Frame Receive Interface
         pgpRxMasters      => pgpRxMasters,
         pgpRxCtrl         => pgpRxCtrl,
         -- AXI-Lite Register Interface (axilClk domain)
         axilClk           => stableClk,
         axilRst           => stableRst,
         axilReadMaster    => axilReadMasters(PGP_INDEX_C),
         axilReadSlave     => axilReadSlaves(PGP_INDEX_C),
         axilWriteMaster   => axilWriteMasters(PGP_INDEX_C),
         axilWriteSlave    => axilWriteSlaves(PGP_INDEX_C));

   ------------------------------------------
   -- Per lane: DMA TX/RX paths and monitors
   ------------------------------------------
   GEN_LANE : for i in NUM_LANES_C-1 downto 0 generate

      U_Tx : entity work.PgpLaneTx
         generic map (
            TPD_G             => TPD_G,
            DMA_AXIS_CONFIG_G => DMA_AXIS_CONFIG_G,
            NUM_VC_G          => NUM_VC_G)
         port map (
            -- DMA Interface (dmaClk domain)
            dmaClk       => dmaClk,
            dmaRst       => dmaRst,
            dmaObMaster  => dmaObMasters(i),
            dmaObSlave   => dmaObSlaves(i),
            -- PGP Interface (pgpClk domain)
            pgpClk       => pgpClk(i),
            pgpRst       => pgpClkRst(i),
            rxlinkReady  => pgpRxOut(i).linkReady,
            txlinkReady  => pgpTxOut(i).linkReady,
            pgpTxMasters => pgpTxMasters(((i+1)*NUM_VC_G)-1 downto (i*NUM_VC_G)),
            pgpTxSlaves  => pgpTxSlaves(((i+1)*NUM_VC_G)-1 downto (i*NUM_VC_G)));

      U_Rx : entity work.PgpLaneRx
         generic map (
            TPD_G             => TPD_G,
            DMA_AXIS_CONFIG_G => DMA_AXIS_CONFIG_G,
            NUM_VC_G          => NUM_VC_G)
         port map (
            -- DMA Interface (dmaClk domain)
            dmaClk          => dmaClk,
            dmaRst          => dmaRst,
            dmaBuffGrpPause => dmaBuffGrpPause,
            dmaIbMaster     => dmaIbMasters(i),
            dmaIbSlave      => dmaIbSlaves(i),
            -- PGP Interface (pgpClk domain)
            pgpClk          => pgpClk(i),
            pgpRst          => pgpClkRst(i),
            rxlinkReady     => pgpRxOut(i).linkReady,
            pgpRxMasters    => pgpRxMasters(((i+1)*NUM_VC_G)-1 downto (i*NUM_VC_G)),
            pgpRxCtrl       => pgpRxCtrl(((i+1)*NUM_VC_G)-1 downto (i*NUM_VC_G)));

      U_TxMon : entity surf.AxiStreamMonAxiL
         generic map (
            TPD_G            => TPD_G,
            COMMON_CLK_G     => false,
            AXIS_CLK_FREQ_G  => PGP_CLK_FREQ_C,
            AXIS_NUM_SLOTS_G => NUM_VC_G,
            AXIS_CONFIG_G    => PGP4_AXIS_CONFIG_C)
         port map (
            -- AXIS Stream Interface
            axisClk          => pgpClk(i),
            axisRst          => pgpClkRst(i),
            axisMasters      => pgpTxMasters(((i+1)*NUM_VC_G)-1 downto (i*NUM_VC_G)),
            axisSlaves       => pgpTxSlaves(((i+1)*NUM_VC_G)-1 downto (i*NUM_VC_G)),
            -- AXI lite slave port for register access
            axilClk          => stableClk,
            axilRst          => stableRst,
            sAxilWriteMaster => axilWriteMasters(TX_MON_INDEX_C+i),
            sAxilWriteSlave  => axilWriteSlaves(TX_MON_INDEX_C+i),
            sAxilReadMaster  => axilReadMasters(TX_MON_INDEX_C+i),
            sAxilReadSlave   => axilReadSlaves(TX_MON_INDEX_C+i));

      U_RxMon : entity surf.AxiStreamMonAxiL
         generic map (
            TPD_G            => TPD_G,
            COMMON_CLK_G     => false,
            AXIS_CLK_FREQ_G  => PGP_CLK_FREQ_C,
            AXIS_NUM_SLOTS_G => NUM_VC_G,
            AXIS_CONFIG_G    => PGP4_AXIS_CONFIG_C)
         port map (
            -- AXIS Stream Interface
            axisClk          => pgpClk(i),
            axisRst          => pgpClkRst(i),
            axisMasters      => pgpRxMasters(((i+1)*NUM_VC_G)-1 downto (i*NUM_VC_G)),
            axisSlaves       => RX_MON_SLAVES_C,
            -- AXI lite slave port for register access
            axilClk          => stableClk,
            axilRst          => stableRst,
            sAxilWriteMaster => axilWriteMasters(RX_MON_INDEX_C+i),
            sAxilWriteSlave  => axilWriteSlaves(RX_MON_INDEX_C+i),
            sAxilReadMaster  => axilReadMasters(RX_MON_INDEX_C+i),
            sAxilReadSlave   => axilReadSlaves(RX_MON_INDEX_C+i));

   end generate GEN_LANE;

end mapping;
