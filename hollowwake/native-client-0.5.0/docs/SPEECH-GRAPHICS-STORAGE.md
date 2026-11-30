# Speech Graphics initialization storage

Actual signed-client run 46535741087 reached the original engine, player login,
FrontEnd and Athena initialization, then exited with code 3. The first fatal
native C++ exception was `boost::filesystem::filesystem_error` from `SG_Com.dll`,
the bundled Speech Graphics Facial Animation SDK 2.0.0-alpha.21. Its private
minidump retains Win32 error 5 (`ERROR_ACCESS_DENIED`). No stable lobby was
observed; Xbox execution has not been tested.

The exact SDK binary's known-folder initializer requests
`FOLDERID_LocalAppData` (`f1b32785-6fba-4fcf-9d55-7b8e7f157091`), appends
`Speech Graphics\Carnival`, and calls Boost filesystem status. The actual dump
contains SDK return locations `0xfcc2d`, `0xfcd32`, and `0x93bbb`, matching the
throwing status function, its wrapper and this directory initializer. These
are stack code candidates corroborated by the corresponding function layouts;
they are not an OS debugger's symbolic stack trace. Proprietary binaries and
raw dumps remain private.

The prior bridge mapped only the user's FortniteGame subtree. It denied SDK
storage outside that subtree. The change queries the same genuine known-folder
API and maps only `Speech Graphics` into
`LocalState/GameClean/6.21/FortniteGame/Saved/Speech Graphics`. It creates and
validates the real scoped root after normal Saved/config initialization.
Directory status, child creation and reads/writes still call real Windows file
APIs. Missing files remain missing; permissions and genuine failures remain
observable. Executable writes, unrelated user folders and traversal remain
denied. No SDK exception, license check, game instruction or content integrity
check is suppressed.

The focused Windows fixture reproduces the old denial, then checks real child
not-found status, directory creation and physically persisted SDK bytes, plus
executable and traversal rejection. Actual subsequent client execution must
establish whether the observed crash is resolved and identify the next failure.
Compilation alone is not lobby or Xbox proof.

Failed metadata paths are retained only in a bounded private journal, selected
by fixed filename into the recipient-encrypted evidence envelope. The public
CI log and public downloads exclude it. The journal now retains the latest 128
unique denied requests: the first implementation's first-128 limit filled
with optional engine configuration probes before the SDK failure and did not
capture its path. The dump and matched SDK initializer provided the evidence
for this change instead.
