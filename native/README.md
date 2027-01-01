# Our own wgpu-native

zwgpu links wgpu-native v29.0.1.1. For **x86_64 Linux** and **x86_64 Windows (gnu)**, the two targets zigame ships
beside the Mac, the archives are our own build of that version, in which a busy graphics card counts as busy. **Every
other target has upstream's archive, without the repairs**: aarch64 Linux, and Windows with MSVC (x86_64 and aarch64).
The Mac has no Vulkan here and needs none of it.

## The repairs

wgpu waits a second for a graphics card before it gives a window its next picture. A card that was busy for longer, with a
render or another game beside it, counted as lost, and the program ended. With `wgpu-hal-29.0.3.patch`
`wgpuSurfaceGetCurrentTexture` says `Timeout` instead, as it always did when Vulkan itself ran out of time: skip the
picture and ask again. There are two such waits, and wgpu has repaired both since, in April and December 2026; the patch
names the commits and puts them onto the version that wgpu-native v29.0.1.1 locks. They concern Vulkan only. A wgpu-native
that has both makes this folder needless.

Two things stay as they are:

- **Setting a window up anew, or closing it, waits for the card without a limit** (`wgpuSurfaceConfigure`). After a
  `Timeout` a program should just ask again, and not set the window up at the same size.
- **A card that is really lost** still ends the program inside wgpu-native.

## The build

`.github/workflows/native.yml` builds both on GitHub's runners whenever this folder changes, and shows the comparison
with upstream's in the run's summary. Nothing in a release was built anywhere else.

| | |
|---|---|
| `versions.sh` | what it is built from and with: upstream's tag and commit, the compilers, the container, checksums |
| `prepare.sh` | fetches the sources, checks each one and puts the patches on |
| `build.sh` | upstream's `make package` with `--locked`, then the licences and `CHANGED.txt` into the archive |
| `compare.sh` | what is different from upstream's archive; it fails where a program built on that one couldn't use ours |

Everything that decides what a library runs on is as upstream had it on the day of its release: Rust 1.93.1 for Linux
and 1.91.1 for Windows, and for Linux a container with glibc 2.28.

## A new build

1. Push the change on a branch and read the comparison in the run's summary.
2. Make a release from **that run's** archives: `gh run download <run>`, check them against the SHA-256 in the summary,
   then `gh release create wgpu-native-v29.0.1.1-<n> --target <commit> wgpu-*-release.zip`.
3. Put the new URLs into `build.zig.zon`, and the hashes `zig fetch` says.
