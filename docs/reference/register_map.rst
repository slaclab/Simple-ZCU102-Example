Application Register Map
========================

Top-level AXI-Lite routing
---------------------------

The top-level entity
(:repo:`firmware/targets/SimpleZcu102Example/hdl/SimpleZcu102Example.vhd`)
does not contain a top-level AXI-Lite crossbar. Instead, it passes the
AXI-Lite bus directly from ``AxiSocUltraPlusCore`` to the ``Application``
entity using the ``APP_ADDR_OFFSET_C`` base address (defined in the
``axi_soc_ultra_plus_core`` package). There is no multi-index top-level
crossbar in this design.

Application crossbar
--------------------

The Application crossbar is declared in
:repo:`firmware/shared/rtl/Application.vhd`. It has three masters
(``NUM_AXIL_MASTERS_C = 3``) with explicit windows, so the PRBS registers keep
their original addresses next to the larger PGPv4 block:

.. list-table::
   :header-rows: 1
   :widths: 20 20 15 45

   * - Index constant
     - Offset
     - Window
     - Slave
   * - ``PRBS_TX_INDEX_C``
     - ``+0x0_0000``
     - 64 KB
     - ``SsiPrbsTx``: AXI-Lite control registers for the PRBS transmitter
   * - ``PRBS_RX_INDEX_C``
     - ``+0x1_0000``
     - 64 KB
     - ``SsiPrbsRx``: AXI-Lite control registers for the PRBS receiver
   * - ``PGP_INDEX_C``
     - ``+0x10_0000``
     - 1 MB
     - ``Pgp4SfpWrapper``: PGPv4 links on the four SFP cages

PGPv4 SFP block
---------------

:repo:`firmware/shared/rtl/Pgp4SfpWrapper.vhd` moves the AXI-Lite bus from
``dmaClk`` to the 156.25 MHz GT stable clock (``surf.AxiLiteAsync``) and
decodes the following windows, relative to the ``PGP_INDEX_C`` base:

.. list-table::
   :header-rows: 1
   :widths: 30 70

   * - Offset
     - Slave
   * - ``0x0_0000 + lane*0x2000``
     - ``Pgp4AxiL`` of the lane (lane slot of ``surf.Pgp4GthUsWrapper``)
   * - ``0x0_1000 + lane*0x2000``
     - GTHE4_CHANNEL DRP of the lane (eye scan)
   * - ``0x0_8000``
     - GTHE4_COMMON DRP (QPLL)
   * - ``0x1_0000 + lane*0x1000``
     - PGP TX ``AxiStreamMonAxiL`` of the lane
   * - ``0x2_0000 + lane*0x1000``
     - PGP RX ``AxiStreamMonAxiL`` of the lane

The PyRogue mirror of this map is ``Pgp4Sfp`` in
:repo:`firmware/python/simple_zcu102_example/_Pgp4Sfp.py`.

Pattern: genAxiLiteConfig
--------------------------

The ``genAxiLiteConfig`` function is a SLAC platform utility that generates
the ``AxiLiteCrossbarMasterConfigArray`` from a base address, an address
bit-width, and a decode bit-width. ``surf.Pgp4GthUsWrapper`` uses it for its
8 KB lane slots. For the platform-level crossbar pattern and address-space
layout, see :hub:`reference/register_map.html`.
