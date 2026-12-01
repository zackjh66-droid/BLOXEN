# Xbox adapter selection, 0.6.28 candidate

The user's actual 0.6.26 Xbox game log ends with:

```
0. 'SraKmd_arden' (Feature Level 11_0)
128/0/1280 MB DedicatedVideo/DedicatedSystem/SharedSystem, Outputs:1, VendorId:0x1414
1. 'Microsoft Basic Render Driver' (Feature Level 11_0)
Error: Failed to choose a D3D11 Adapter.
FPlatformMisc::RequestExit(1)
```

This is an original-engine requested exit at adapter selection. The preceding
TSF/IMM error was followed by Slate initialization and adapter enumeration; it
is not the final stopping operation. The log reports5GB physical memory, about
378MB process physical usage, and about4840MB free. App type is already Game.

The launcher previously appended the original `-AllowSoftwareRendering` option
only on Windows.Desktop and Windows.Server. The Xbox branch omitted it. Static
inspection of the exact6.21 client confirms that the flag result is stored at
RVA0x1beccd0, and the Microsoft vendor0x1414 filter checks it at0x1becfca–fd8.
The error is emitted by the following adapter-selection result check.

The 0.6.28 candidate includes Windows.Xbox in this option's existing policy.
It permits the original engine to evaluate the real Microsoft-vendor console
adapter. It does not force the software driver, substitute a vendor ID,
manufacture a feature level, alter engine instructions or skip device creation.
The unchanged original adapters, selection order, D3D11CreateDevice results and
swap-chain checks still decide whether graphics initialization succeeds.

This corrects a confirmed launch-policy omission. Physical Xbox verification
must establish whether the chosen adapter creates a usable device/swap chain,
then whether the original engine reaches loading/login/lobby. It is not proof
of a working Xbox lobby or solo Playground. The signed0.6.26 rollback remains.
