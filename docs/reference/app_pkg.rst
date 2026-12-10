Package Reference
=================

``Simple-ZCU102-Example`` does not ship a platform-level VHDL package
(``firmware/shared/rtl/AppPkg.vhd`` is absent from this design).
Application-relevant constants are declared directly in the top-level
entity's architecture body.

This design has no DSP data path, no sample-rate conversion, and no DAC
waveform generator. As a result, sample-bus-width and sample-rate constants
are not present.

Top-level constants
-------------------

The following constants are declared in the ``architecture top_level`` body of
:repo:`firmware/targets/SimpleZcu102Example/hdl/SimpleZcu102Example.vhd`:

.. list-table::
   :header-rows: 1
   :widths: 30 15 55

   * - Constant
     - Value
     - Purpose
   * - ``PRBS_DMA_LANE_C``
     - ``0``
     - DMA lane of the PRBS application traffic
   * - ``XVC_DMA_LANE_C``
     - ``1``
     - DMA lane of the XVC (Xilinx Virtual Cable) JTAG-over-Ethernet traffic
   * - ``PGP_DMA_LANE_C``
     - ``2``
     - First PGPv4 DMA lane; PGPv4 SFP lane ``i`` is DMA lane ``2 + i`` and
       ``TDEST`` is the PGP virtual channel
   * - ``DMA_SIZE_C``
     - ``6``
     - Number of DMA lanes (``PGP_DMA_LANE_C + 4``)

The PGPv4 block constants (four lanes, four virtual channels, 10.3125 Gbps)
are fixed in :repo:`firmware/shared/rtl/Pgp4SfpWrapper.vhd` and mirrored by
the ``PGP4_SFP_*`` constants of
:repo:`firmware/python/simple_zcu102_example/_Pgp4Sfp.py`.

For the platform-level register map and crossbar patterns, see
:hub:`reference/register_map.html`.
