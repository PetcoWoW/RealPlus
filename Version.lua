-- Real+: the version and build, written by the release (.github/workflows/release.yml) into the zip. A /reload reads
-- this file again; the .toc's Version and X-Build are only read when the game starts. In the repo it's empty:
-- Core.lua's numbers from the .toc stand.
local ADDON, RP = ...
