Architecture Overview (Simple-ZCU102-Example)
=============================================

``Simple-ZCU102-Example`` is a PRBS loopback and PGPv4 link test design
targeting the Xilinx ZCU102 evaluation board (``XCZU9EG-FFVB1156-2-E``). It
exercises the SLAC ``axi-soc-ultra-plus-core`` DMA and register-access
infrastructure without an ADC/DAC data path. For the platform-level
architectural patterns (DMA engine, PS/PL bridge, Rogue TCP protocols), see
:hub:`explanation/architecture.html`.

Topology
--------

The design instantiates two top-level blocks beyond the platform core:

- **Application**: contains a PRBS transmitter (``SsiPrbsTx``) and a PRBS
  receiver (``SsiPrbsRx``) connected back-to-back over DMA lane 0, and the
  PGPv4 SFP block (``Pgp4SfpWrapper``): one PGPv4 link per SFP cage at
  10.3125 Gbps with four virtual channels, one DMA lane per link
  (DMA lanes 2 to 5, ``TDEST`` = virtual channel), a GT DRP with the surf
  eye scan on every lane and AXI stream monitors on the PGP TX and RX
  virtual channels. The Application crossbar routes register access with
  ``PRBS_TX_INDEX_C = 0``, ``PRBS_RX_INDEX_C = 1`` and ``PGP_INDEX_C = 2`` (see
  :doc:`../reference/register_map`).
- **DmaXvcWrapper**: connects DMA lane 1 to an XVC (Xilinx Virtual Cable)
  endpoint, providing JTAG-over-Ethernet access to the FPGA fabric.

DMA is configured with ``DMA_SIZE_C = 6`` lanes (see :doc:`../reference/app_pkg`).
The host-side PyRogue tree wires software PRBS primitives to DMA lane 0 and
to VC0 of every PGPv4 lane for loopback verification (see
:doc:`../reference/pyrogue_tree`).

Clock domains
-------------

This design operates with two clocks supplied by ``AxiSocUltraPlusCore``:

- ``axilClk`` (100 MHz): AXI-Lite register access from the PS.
- ``dmaClk`` (250 MHz): DMA engine and Application logic.

The ``Application`` entity bridges ``axilClk`` to ``dmaClk`` using
``surf.AxiLiteAsync``. A third clock (156.25 MHz) is derived from ``axilClk``
by an on-chip MMCM (``U_XVC_PLL``); it clocks the XVC module and is the
stable/DRP clock of the PGPv4 GTs, whose own user clocks come from the
156.25 MHz Si570 reference on ``MGTREFCLK0_230``. All of these are declared
asynchronous to each other in the XDC (see :doc:`../reference/rtl_top_entity`).

There is no ADC sample clock or DAC DSP clock in this design.

For the platform-level clock-domain discussion (dmaClk derivation, CDC
patterns), see :hub:`explanation/architecture.html#clock-domains`.
