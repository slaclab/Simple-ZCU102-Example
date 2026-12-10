Top-Level RTL Entity
====================

The top-level entity is ``SimpleZcu102Example``, defined in
:repo:`firmware/targets/SimpleZcu102Example/hdl/SimpleZcu102Example.vhd`.
FPGA part: ``XCZU9EG-FFVB1156-2-E``.

Entity surface
--------------

.. list-table:: Generics
   :header-rows: 1
   :widths: 30 20 50

   * - Generic
     - Type
     - Description
   * - ``TPD_G``
     - ``time``
     - Propagation delay (default: ``1 ns``)
   * - ``BUILD_INFO_G``
     - ``BuildInfoType``
     - Build metadata injected at synthesis time

.. list-table:: Ports
   :header-rows: 1
   :widths: 25 10 15 50

   * - Port
     - Direction
     - Type
     - Description
   * - ``sfpGtTxP``, ``sfpGtTxN``
     - out
     - ``slv(3 downto 0)``
     - SFP0..SFP3 GT transmit pairs (bank 230 MGTH channels 0..3)
   * - ``sfpGtRxP``, ``sfpGtRxN``
     - in
     - ``slv(3 downto 0)``
     - SFP0..SFP3 GT receive pairs
   * - ``sfpTxDisable``
     - out
     - ``slv(3 downto 0)``
     - SFP TX disable, driven low (transmitters enabled)
   * - ``userGtClkP``, ``userGtClkN``
     - in
     - ``slv(1 downto 0)``
     - User MGT reference clocks; index 1 is the Si570 ``USER_MGT_SI570_CLOCK2``
       on ``MGTREFCLK0_230`` (156.25 MHz, PGPv4 reference), index 0
       (bank 129) is unused
   * - ``vPIn``
     - in
     - ``sl``
     - SYSMON VP differential input
   * - ``vNIn``
     - in
     - ``sl``
     - SYSMON VN differential input

The port names match the pin constraints of the platform core
(``axi-soc-ultra-plus-core/hardware/XilinxZcu102/xdc/XilinxZcu102.xdc``).

Instantiated blocks
-------------------

.. list-table::
   :header-rows: 1
   :widths: 35 65

   * - Instance
     - Description
   * - ``U_XVC_PLL`` (``surf.ClockManagerUltraScale``)
     - MMCM that derives the 156.25 MHz clock from the 100 MHz ``axilClk``
       supplied by ``AxiSocUltraPlusCore``; used by the XVC module and as
       the PGPv4 GT stable/DRP clock
   * - ``U_Core`` (``axi_soc_ultra_plus_core.AxiSocUltraPlusCore``)
     - Platform core: DMA engine, AXI-Lite PS bridge, SysMon.
       Provides ``dmaClk`` (250 MHz), ``axilClk`` (100 MHz),
       ``dmaBuffGrpPause`` and the application AXI-Lite master bus
   * - ``U_App`` (``work.Application``)
     - Application logic: PRBS TX and RX on DMA lane 0, PGPv4 links on the
       four SFP cages on DMA lanes 2 to 5 (``work.Pgp4SfpWrapper``)
   * - ``U_XVC`` (``surf.DmaXvcWrapper``)
     - XVC (Xilinx Virtual Cable) handler on DMA lane 1

Clock domains
-------------

- ``axilClk`` (100 MHz): AXI-Lite register access; sourced from
  ``AxiSocUltraPlusCore``.
- ``dmaClk`` (250 MHz): DMA and Application logic; sourced from
  ``AxiSocUltraPlusCore``.
- ``clk156`` (156.25 MHz): XVC clock and PGPv4 GT stable clock, from
  ``U_XVC_PLL``. The ``Pgp3GthUsIp10G`` GT core was generated with a
  156.25 MHz free-running clock, so this clock keeps the GT wizard reset
  timers and the DRP (eye scan) clock at the intended rate.
- PGP clocks (156.25 MHz per lane): the GT ``TXUSRCLK2``/``RXUSRCLK2`` of each
  SFP lane, derived from ``TXOUTCLK``/``RXOUTCLK`` (312.5 MHz).

The ``Application`` entity crosses from ``axilClk`` to ``dmaClk`` using
``surf.AxiLiteAsync``; ``Pgp4SfpWrapper`` crosses again from ``dmaClk`` to
``clk156`` for the PGP registers and DRP. There is no ADC/DAC sample clock in
this design.

Async clock groups (XDC)
------------------------

The XDC (:repo:`firmware/targets/SimpleZcu102Example/hdl/SimpleZcu102Example.xdc`)
declares:

- the 156.25 MHz MMCM output (``U_XVC_PLL``) asynchronous to the DMA clock
  (``U_Core`` PLL ``CLKOUT0``);
- ``create_clock`` on the PGPv4 reference clock port ``userGtClkP[1]``
  (6.4 ns) and on the ``RXOUTCLK``/``TXOUTCLK`` pins of the four
  ``GTHE4_CHANNEL`` primitives (3.2 ns);
- per lane, the PGP RX clock, PGP TX clock, reference clock, DMA clock and
  156.25 MHz MMCM clock as mutually asynchronous groups.

For the platform-level architecture overview, see
:hub:`explanation/architecture.html`.
