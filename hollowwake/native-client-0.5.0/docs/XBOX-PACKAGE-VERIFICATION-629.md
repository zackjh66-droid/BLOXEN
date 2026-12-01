# Xbox package verification, 0.6.29 candidate

Physical Xbox report for 0.6.28 returns -2146869232 / 0x80096010 before client startup. Redirected bindings: 843 total / 0 missing. Platform bindings: 838 total / 22 missing, all delayed or non-main; required load-time bindings: 0 missing. All 139 data files / 26,449,827,840 bytes and all 53 code-inventory files were present. No original entry, loading screen or lobby is established for that attempt.

The old verifier returned TRUST_E_BAD_DIGEST for BOTH Package.Status.VerifyIsOK()==false and VerifyContentIntegrityAsync()==false. The existing report cannot distinguish these operations. The hosted signed 0.6.28 MSIX independently passes all 76 file sizes / 3,870 signed SHA-256 block hashes. This does not establish the installed Xbox copy or its OS package status.

Changes preserve the signed identity, OS signature kind, usable-package status and OS content-integrity requirements. Refresh the read-only Package.Status object while a pure deployment/servicing transition is active, bounded to four seconds. Permanent failure bits never become success. A package-verification failure no longer consumes the one-shot native execution gate; a subsequent repaired installation can retry before any client initialization. Once verified native initialization is accepted, the one-shot restriction remains.

Fixed diagnostic classifications (all numeric; no tokens, raw file contents or account paths):

- 902: fresh OS status sample; flags below; HRESULT=0 only for VerifyIsOK true; total=retry number.
- 903: OS content-integrity operation started.
- 904: OS content-integrity operation returned true.
- 905: OS content-integrity operation returned false.
- 906: original HRESULT from the OS integrity operation exception.
- 910: block-map audit cannot parse/read the installed signed block map (error identifies the validation step).
- 911: block-map file index in RVA, actual attribute/read-path Win32 error.
- 912: file index in RVA, failed block in total, error=PackageFileResult enum (1 invalid count, 2 read failure, 3 hash mismatch, 4 extra bytes, 5 digest API failure).
- 913: independent file audit complete; total=file count; missing=failed files. This NEVER overrides an OS refusal.
- 914: actual HRESULT or bounded parse failure during the independent audit.

Status flags: 1 DataOffline, 2 DependencyIssue, 4 DeploymentInProgress, 8 Disabled, 16 IsPartiallyStaged, 32 LicenseIssue, 64 Modified, 128 NeedsRemediation, 256 NotAvailable, 512 PackageOffline, 1024 Servicing, 2048 Tampered. These are Hollowwake's diagnostic bit assignments, not native enum constants.

Recovered attempt reports now retain the original attempt's package version rather than falsely labelling old logs as current-version execution. Managed launch-return reporting also retains the exact native result even if the native log cannot be read.

Remaining requirement: physical Xbox results must identify whether the refusal is unusable package status, OS content-integrity false, or an OS exception; if a block mismatches, the report identifies its exact file index and block. No failing check has been bypassed. This candidate does not demonstrate Xbox graphics initialization, an original loading screen, lobby or playable Solo Island. The 0.6.26 companion/rollback and existing installed game data remain preserved.
