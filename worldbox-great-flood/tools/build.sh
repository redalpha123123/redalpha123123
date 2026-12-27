#!/usr/bin/env bash
# Compiles the mod against the game's own files, the same way NeoModLoader does at game start.
# Usage: tools/build.sh <worldbox folder> <NeoModLoader.dll>
set -euo pipefail
here="$(cd "$(dirname "$0")/.." && pwd)"
game="$1"; nml="$2"
managed="$game/worldbox_Data/Managed"
extra="$game/worldbox_Data/StreamingAssets/mods/NML"
csc="$(find /usr/lib/dotnet/sdk /usr/share/dotnet/sdk -path '*Roslyn/bincore/csc.dll' 2>/dev/null | sort | tail -1 || true)"
out="$(mktemp -d)"
args=(/nologo /noconfig /nostdlib+ /unsafe+ /target:library /langversion:9 /warn:4 /nowarn:1701,1702 "/out:$out/GreatFlood.dll")
args+=(/define:NML_WINDOWS,NML_GAME_VERSION_0_51_2,NML_GAME_VERSION_0_51)
for dll in "$managed"/*.dll; do
  [ "$(basename "$dll")" = "Assembly-CSharp.dll" ] || args+=("/r:$dll")
done
for dll in "$extra"/Assemblies/*.dll "$extra/Assembly-CSharp-Publicized.dll" "$nml"; do args+=("/r:$dll"); done
while IFS= read -r file; do args+=("$file"); done < <(find "$here/GreatFlood" -name '*.cs' | sort)
dotnet "$csc" "${args[@]}"
echo "Build is fine: $out/GreatFlood.dll"
