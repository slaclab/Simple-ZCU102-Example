#!/usr/bin/env python3
#-----------------------------------------------------------------------------
# This file is part of the 'Simple-ZCU102-Example'. It is subject to
# the license terms in the LICENSE.txt file found in the top-level directory
# of this distribution and at:
#    https://confluence.slac.stanford.edu/display/ppareg/LICENSE.html.
# No part of the 'Simple-ZCU102-Example', including this file, may be
# copied, modified, propagated, or distributed except according to the terms
# contained in the LICENSE.txt file.
#-----------------------------------------------------------------------------
# Statistical eye scan of the PGPv4 SFP lanes, on the surf eye-scan runner
# (surf.xilinx.eyescan.runEyeScan): Status, Probe, Bathtub, Eye and Margin.
#-----------------------------------------------------------------------------
import setupLibPaths  # noqa: F401 (adds the python/ paths)

import argparse
import sys

import surf.protocols.pgp  as pgp
import surf.xilinx.eyescan as es

import simple_zcu102_example

#################################################################

def main():
    parser = argparse.ArgumentParser()

    parser.add_argument(
        "--ip",
        type     = str,
        required = True,
        help     = "ETH Host Name (or IP address)",
    )

    es.addEyeScanArguments(parser)
    parser.set_defaults(lanes='0-3', lineRate=simple_zcu102_example.PGP4_SFP_LINE_RATE_GBPS)
    args = parser.parse_args()

    numLane = simple_zcu102_example.PGP4_SFP_NUM_LANES

    # Checks the arguments and creates the run folder before the board is touched
    plan = es.prepareEyeScan(args, numLane)

    #################################################################

    # Idle PGP4 links: no polling and no read at start
    with simple_zcu102_example.Root(
        ip       = args.ip,
        pollEn   = False,
        initRead = False,
    ) as root:
        pgpSfp = root.Application.Pgp4Sfp
        lanes  = [es.EyeScanLane(lane, pgpSfp.PgpGtDrp[lane], pgp.Pgp4EyeScanLink(pgpSfp.Lane[lane]))
                  for lane in range(numLane)]
        return es.runEyeScan(
            args,
            plan,
            lanes,
            version   = root.AxiSocCore.AxiVersion,
            extraMeta = {'traffic': args.traffic},
        )

#################################################################

if __name__ == "__main__":
    sys.exit(main())
