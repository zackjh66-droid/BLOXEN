# Automatic installed signing-metadata collection

0.6.30 adds evidence to the real launch path before the OS content-integrity call. A failed attempt uses the existing authenticated device-report uploader; reopening after a crash uses the existing queued-report recovery. No manual metadata-file navigation or raw file upload is required.

NATIVE_PACKAGE_METADATA code 1 identifies AppxBlockMap.xml, code 2 AppxSignature.p7x, and code 3 AppxMetadata/CodeIntegrity.cat in Package.Current.InstalledLocation. Successful records contain the measured byte count and lowercase SHA256 digest. Failed reads contain the real Win32 error; failed BCrypt operations retain their failing NTSTATUS numeric value in HRESULT. Code 915 records IsDevelopmentMode as flags (0 or 1) and SignatureKind as registered. No account fields, paths, certificates or proprietary file contents are uploaded.

The read-only collector rejects directories, reparse points, empty files and files larger than 4 MiB. It checks exact reads and rejects trailing bytes. It does not repair files, accept a failed OS verifier, invoke client entry or change import inventories. A matching hash is evidence about one installed file, not proof that Fortnite or Xbox compatibility works.

The native test uses actual files, BCrypt and a known SHA256 vector; it checks changed bytes, sharing violation, missing file, empty/directory/oversize rejection. Managed and backend tests retain exact digests and errors and reject malformed hashes, URLs, paths and unexpected fields. The integrated Windows test independently compares all three native-recorded digests with the real installed files. Physical Xbox collection remains unverified until the new package is tested.

The 0.6.29 game-containing release, companion, existing data and rollback remain preserved. This collection change is not a demonstrated resolution of the Xbox integrity refusal or a functioning Xbox lobby.
