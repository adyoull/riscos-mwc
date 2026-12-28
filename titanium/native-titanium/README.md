<!-- Additions By Martin Eastwood -->
<!-- SPDX-License-Identifier: MIT -->
# MWC-Power for dual-core Titanium

[Download MWCTitanium.zip](https://github.com/RiscOSOne/MWC/raw/refs/heads/main/downloads/MWCTitanium.zip) · [Physical test results](../README.md#real-titanium-test-results)

MWC 1.21 (build 121, interface level 17) runs one native worker on core 1. RISC OS and the calling application run on core 0. The ten warm resets were tested on RISC OS 5.49 with the softloaded Ti549G20 ROM (TiPCIFix 0.20). The ROM and its NVMe changes are separate from this download. Earlier ROM trials froze during warm resets.

## Load MWC-Power

1. Extract the ZIP into a fresh directory with a RISC OS archive tool that preserves ARC0 filetypes. Start with core 1 free. Leave MWC-Ti, SMPLib, SMPHelper and other core managers unloaded.
2. Make the extracted `MWCTitanium` directory current. At the star prompt, enter these commands one at a time.

```text
Set MWC$TiTrial 549
RMLoad MWC-Power
Unset MWC$TiTrial
MWCInfo
```

The variable enables the hardware trial for this load. Unset it even if the load fails. It does not check the ROM version. If the module reports that core 1 was already released, save your work and power-cycle the board before retrying.

## Run the demos

Open `A15Jobs` in the Filer. Double-click `RunBASIC`, wait for checksum `FC256A09`, then close the window. Run `RunC` the same way and check for `B5C456E4`. Each demo completes two jobs on core 1. Both timing passes use the same single worker. Use `*MWCInfo` for native worker information. The bundled !Cores monitor is for A15Emulate.

## Restart using MWCReset

Save your work, let all jobs finish and close the demos. With MWC-Power loaded, enter **`*MWCReset`**. This restarts the computer. Core 0 waits for the worker to acknowledge shutdown and checks that CPU1 has powered off before calling OS_Reset.

If the command cancels, read the error. Finish any active jobs, then retry `*MWCReset`. If shutdown still fails, save your work and power-cycle the board. Do not bypass the check with a direct OS_Reset. After the desktop returns, repeat the load commands before running another demo.

## Build from source

The module sources are in `native-titanium`. The editable BBC BASIC files are in `basic`. The DDE C demo, library and row routines are in `A15Jobs/c`, `A15Jobs/h` and `A15Jobs/s`. Run `A15Jobs.BuildDDE` after the DDE's !SetPaths to rebuild the C demo. See the [module interface](INTERFACE.md) for SWIs and statistics.

From the repository root, with GNU Arm binutils on PATH, reproduce the tested module and package it with the tracked demo files. The date is embedded in the module help text.

```sh
(cd native-titanium && MWC_BUILD_DATE='28 Dec 2026' sh build.sh)
python3 tools/package.py --titanium-module native-titanium/dist/MWC-Power,ffa
```

Tested MWC-Power SHA-256 is `49670a52cb2142d0e101d0d724f1370330544d8763b9974e247027f7da4cc212`.

Original MWC by Andrew Youll. Additions By Martin Eastwood. [MIT licence](LICENSE)
