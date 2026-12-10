-------------------------------------------------------------------------------
-- Company    : SLAC National Accelerator Laboratory
-------------------------------------------------------------------------------
-- Description: Top Level Firmware Target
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

library surf;
use surf.StdRtlPkg.all;
use surf.AxiStreamPkg.all;
use surf.AxiLitePkg.all;

library axi_soc_ultra_plus_core;
use axi_soc_ultra_plus_core.AxiSocUltraPlusPkg.all;

entity SimpleZcu102Example is
   generic (
      TPD_G        : time := 1 ns;
      BUILD_INFO_G : BuildInfoType);
   port (
      -- SFP Ports (bank 230 MGTH channels 0..3 = SFP0..SFP3)
      sfpGtTxP     : out   slv(3 downto 0);
      sfpGtTxN     : out   slv(3 downto 0);
      sfpGtRxP     : in    slv(3 downto 0);
      sfpGtRxN     : in    slv(3 downto 0);
      sfpTxDisable : out   slv(3 downto 0);
      -- User MGT Reference Clocks
      -- [1] = MGTREFCLK0_230, Si570 USER_MGT_SI570_CLOCK2 (156.25 MHz factory default), PGPv4 refclk
      -- [0] = MGTREFCLK0_129, Si570 USER_MGT_SI570_CLOCK1, unused
      userGtClkP   : in    slv(1 downto 0);
      userGtClkN   : in    slv(1 downto 0);
      -- SYSMON Ports
      vPIn         : in    sl;
      vNIn         : in    sl);
end SimpleZcu102Example;

architecture top_level of SimpleZcu102Example is

   -- DMA lane map: [0] PRBS, [1] XVC, [2..5] PGPv4 SFP0..SFP3 (TDEST = virtual channel)
   constant PRBS_DMA_LANE_C : natural  := 0;
   constant XVC_DMA_LANE_C  : natural  := 1;
   constant PGP_DMA_LANE_C  : natural  := 2;  -- first PGPv4 lane
   constant DMA_SIZE_C      : positive := PGP_DMA_LANE_C + 4;

   signal dmaClk          : sl;
   signal dmaRst          : sl;
   signal dmaBuffGrpPause : slv(7 downto 0);
   signal dmaObMasters    : AxiStreamMasterArray(DMA_SIZE_C-1 downto 0) := (others => AXI_STREAM_MASTER_INIT_C);
   signal dmaObSlaves     : AxiStreamSlaveArray(DMA_SIZE_C-1 downto 0)  := (others => AXI_STREAM_SLAVE_FORCE_C);
   signal dmaIbMasters    : AxiStreamMasterArray(DMA_SIZE_C-1 downto 0) := (others => AXI_STREAM_MASTER_INIT_C);
   signal dmaIbSlaves     : AxiStreamSlaveArray(DMA_SIZE_C-1 downto 0)  := (others => AXI_STREAM_SLAVE_FORCE_C);

   signal axilClk         : sl;
   signal axilRst         : sl;
   signal axilReadMaster  : AxiLiteReadMasterType;
   signal axilReadSlave   : AxiLiteReadSlaveType  := AXI_LITE_READ_SLAVE_EMPTY_DECERR_C;
   signal axilWriteMaster : AxiLiteWriteMasterType;
   signal axilWriteSlave  : AxiLiteWriteSlaveType := AXI_LITE_WRITE_SLAVE_EMPTY_DECERR_C;

   signal clk156 : sl;
   signal rst156 : sl;

begin

   -- Enable the SFP transmitters
   sfpTxDisable <= (others => '0');

   ---------------------------------------------------------------------------
   -- 156.25 MHz clock for XVC and for the PGPv4 GT stable/DRP clock: the
   -- Pgp3GthUsIp10G GT core used by the PGPv4 lanes was generated with a
   -- 156.25 MHz free-running clock (FREERUN_FREQUENCY), so this MMCM output
   -- keeps the GT wizard reset timers and the DRP clock at the intended rate,
   -- independent of the GT reference clock.
   ---------------------------------------------------------------------------
   U_XVC_PLL : entity surf.ClockManagerUltraScale
      generic map(
         TPD_G              => TPD_G,
         TYPE_G             => "MMCM",
         INPUT_BUFG_G       => true,
         FB_BUFG_G          => true,
         RST_IN_POLARITY_G  => '1',
         NUM_CLOCKS_G       => 1,
         -- MMCM attributes
         BANDWIDTH_G        => "OPTIMIZED",
         CLKIN_PERIOD_G     => 10.0,    -- 100MHz
         DIVCLK_DIVIDE_G    => 8,       -- 12.5MHz = 100MHz/8
         CLKFBOUT_MULT_F_G  => 96.875,  -- 1210.9375MHz = 96.875 x 12.5MHz
         CLKOUT0_DIVIDE_F_G => 7.75)    -- 156.25MHz = 1210.9375MHz/7.75
      port map(
         -- Clock Input
         clkIn     => axilClk,
         rstIn     => axilRst,
         -- Clock Outputs
         clkOut(0) => clk156,
         -- Reset Outputs
         rstOut(0) => rst156);

   -----------------------
   -- Common Platform Core
   -----------------------
   U_Core : entity axi_soc_ultra_plus_core.AxiSocUltraPlusCore
      generic map (
         TPD_G             => TPD_G,
         BUILD_INFO_G      => BUILD_INFO_G,
         EXT_AXIL_MASTER_G => false,
         DMA_SIZE_G        => DMA_SIZE_C)
      port map (
         ------------------------
         --  Top Level Interfaces
         ------------------------
         -- DSP Clock and Reset Monitoring
         dspClk          => '0',
         dspRst          => '0',
         -- AUX Clock and Reset
         auxClk          => axilClk,    -- 100 MHz
         auxRst          => axilRst,
         -- DMA Interfaces  (dmaClk domain)
         dmaClk          => dmaClk,     -- 250 MHz
         dmaRst          => dmaRst,
         dmaBuffGrpPause => dmaBuffGrpPause,
         dmaObMasters    => dmaObMasters,
         dmaObSlaves     => dmaObSlaves,
         dmaIbMasters    => dmaIbMasters,
         dmaIbSlaves     => dmaIbSlaves,
         -- Application AXI-Lite Interfaces [0x80000000:0xFFFFFFFF] (appClk domain)
         appClk          => axilClk,
         appRst          => axilRst,
         appReadMaster   => axilReadMaster,
         appReadSlave    => axilReadSlave,
         appWriteMaster  => axilWriteMaster,
         appWriteSlave   => axilWriteSlave,
         -- SYSMON Ports
         vPIn            => vPIn,
         vNIn            => vNIn);

   --------------
   -- Application
   --------------
   U_App : entity work.Application
      generic map (
         TPD_G            => TPD_G,
         AXIL_BASE_ADDR_G => APP_ADDR_OFFSET_C)
      port map (
         -- SFP PGPv4 Ports
         sfpGtTxP        => sfpGtTxP,
         sfpGtTxN        => sfpGtTxN,
         sfpGtRxP        => sfpGtRxP,
         sfpGtRxN        => sfpGtRxN,
         sfpRefClkP      => userGtClkP(1),
         sfpRefClkN      => userGtClkN(1),
         -- GT Stable Clock and Reset (156.25 MHz)
         stableClk       => clk156,
         stableRst       => rst156,
         -- DMA Interfaces  (dmaClk domain)
         dmaClk          => dmaClk,
         dmaRst          => dmaRst,
         dmaBuffGrpPause => dmaBuffGrpPause,
         -- PRBS DMA lane
         dmaObMaster     => dmaObMasters(PRBS_DMA_LANE_C),
         dmaObSlave      => dmaObSlaves(PRBS_DMA_LANE_C),
         dmaIbMaster     => dmaIbMasters(PRBS_DMA_LANE_C),
         dmaIbSlave      => dmaIbSlaves(PRBS_DMA_LANE_C),
         -- PGPv4 DMA lanes
         pgpDmaObMasters => dmaObMasters(PGP_DMA_LANE_C+3 downto PGP_DMA_LANE_C),
         pgpDmaObSlaves  => dmaObSlaves(PGP_DMA_LANE_C+3 downto PGP_DMA_LANE_C),
         pgpDmaIbMasters => dmaIbMasters(PGP_DMA_LANE_C+3 downto PGP_DMA_LANE_C),
         pgpDmaIbSlaves  => dmaIbSlaves(PGP_DMA_LANE_C+3 downto PGP_DMA_LANE_C),
         -- AXI-Lite Interface (axilClk domain)
         axilClk         => axilClk,
         axilRst         => axilRst,
         axilWriteMaster => axilWriteMaster,
         axilWriteSlave  => axilWriteSlave,
         axilReadMaster  => axilReadMaster,
         axilReadSlave   => axilReadSlave);

   -------------
   -- XVC Module
   -------------
   U_XVC : entity surf.DmaXvcWrapper
      generic map (
         TPD_G             => TPD_G,
         DMA_AXIS_CONFIG_G => DMA_AXIS_CONFIG_C)
      port map (
         -- 156.25MHz XVC Clock/Reset (xvcClk156 domain)
         xvcClk156   => clk156,
         xvcRst156   => rst156,
         -- DMA Interface (dmaClk domain)
         dmaClk      => dmaClk,
         dmaRst      => dmaRst,
         dmaObMaster => dmaObMasters(XVC_DMA_LANE_C),
         dmaObSlave  => dmaObSlaves(XVC_DMA_LANE_C),
         dmaIbMaster => dmaIbMasters(XVC_DMA_LANE_C),
         dmaIbSlave  => dmaIbSlaves(XVC_DMA_LANE_C));

end top_level;
