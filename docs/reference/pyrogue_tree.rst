PyRogue Device Tree
===================

The ``simple_zcu102_example`` Python package
(:repo:`firmware/python/simple_zcu102_example/`) has three files: ``_Root.py``
(the top-level device), ``_Application.py`` (the application sub-device) and
``_Pgp4Sfp.py`` (the PGPv4 SFP block and its constants). There is no separate
RFSoC layer in this package.

Hierarchy
---------

.. code-block:: text

   Root  (_Root.py)
   ├── AxiSocCore             (offset 0x04_0000_0000)  - axi_soc_ultra_plus_core
   ├── Application            (offset 0x04_8000_0000)  - simple_zcu102_example
   │   ├── SsiPrbsTx          (offset 0x0_0000)        - surf.protocols.ssi
   │   ├── SsiPrbsRx          (offset 0x1_0000)        - surf.protocols.ssi
   │   └── Pgp4Sfp            (offset 0x10_0000)       - simple_zcu102_example (_Pgp4Sfp.py)
   │       ├── Lane[0..3]           (lane*0x2000)             - surf.protocols.pgp.Pgp4AxiL
   │       ├── PgpGtDrp[0..3]       (lane*0x2000 + 0x1000)    - surf.xilinx.Gthe4Channel (EyeScan child)
   │       ├── PgpQpllDrp           (0x8000)                  - surf.xilinx.Gthe4Common
   │       ├── PgpTxAxisMon[0..3]   (0x1_0000 + lane*0x1000)  - surf.axi.AxiStreamMonAxiL
   │       └── PgpRxAxisMon[0..3]   (0x2_0000 + lane*0x1000)  - surf.axi.AxiStreamMonAxiL
   ├── prbsRx                 - pr.utilities.prbs.PrbsRx (software-side, DMA lane 0)
   ├── prbTx                  - pr.utilities.prbs.PrbsTx (software-side, DMA lane 0)
   ├── PgpSwPrbsRx[0..3]      - pr.utilities.prbs.PrbsRx (software-side, DMA lane 2+lane, VC0)
   └── PgpSwPrbsTx[0..3]      - pr.utilities.prbs.PrbsTx (software-side, DMA lane 2+lane, VC0)

``Root`` also wires DMA lane 1 to an XVC (Xilinx Virtual Cable) protocol
handler for JTAG-over-Ethernet access.

``Pgp4Sfp`` registers the RX reset hook of every ``EyeScan`` child
(``surf.protocols.pgp.Pgp4EyeScanLink.connectRxReset``), so the eye scan can
pulse ``Lane[n].Ctrl.ResetRx`` and wait on ``Lane[n].RxStatus.PhyRxActive``.

Public surface
--------------

:repo:`firmware/python/simple_zcu102_example/__init__.py` re-exports:

- ``Pgp4Sfp`` and the constants ``PGP4_SFP_NUM_LANES``, ``PGP4_SFP_NUM_VC``,
  ``PGP4_SFP_LINE_RATE_GBPS`` and ``PGP4_SFP_DMA_LANE_BASE`` (from ``_Pgp4Sfp.py``)
- ``Application`` (from ``_Application.py``)
- ``Root`` (from ``_Root.py``)

Startup sequence
----------------

The ``Root.__init__`` method (see :repo:`firmware/python/simple_zcu102_example/_Root.py`)
performs the following steps:

- Optionally starts a ZMQ server (enabled by default, ``zmqSrvEn=True``).
- Opens a TCP memory client to port 9000 for AXI-Lite register access.
- Opens TCP stream clients: port 10000 (DMA lane 0, application data),
  port 10512 (DMA lane 1, XVC) and ports 11024, 11536, 12048 and 12560
  (DMA lanes 2 to 5, VC0 of PGPv4 SFP0 to SFP3).
- Creates the XVC protocol handler and connects it to DMA lane 1.
- Adds ``AxiSocCore`` (``numDmaLanes = 6``) and ``Application`` to the device tree.
- Adds a software-side PRBS receiver (``prbsRx``) and transmitter (``prbTx``)
  connected to DMA lane 0, and one PRBS TX/RX pair per PGPv4 lane on VC0.

``Root.start()`` then writes the 10.3125 Gb/s line rate to the ``EyeScan``
child of every PGP lane (``LineRateGbps`` is a local variable that can only be
set once the root has started).

No clock initialization, RFDC tile setup, or multi-tile synchronization is
performed.

For the platform-level PyRogue API reference, see
:hub:`reference/pyrogue_api.html`.
