# Sotto for Linux

Two ways to give Linux a VBAN sound card. Both are part of the **Sotto** project and build the SDK
from `../sdk`.
- **`kernel/`: `snd-vban`.** An ALSA virtual sound card in the kernel, which needs no daemon.
  Playback leaves as a VBAN stream; capture plays a received one. See `kernel/README.md`.
- **`pipewire/`: `sotto-pw`.** Creates "Sotto out" (a sink sent as VBAN) and "Sotto in" (a source
  fed from VBAN) on PipeWire, in user space, with no kernel module.

```bash
git clone https://github.com/adilhtepe/sotto
make -C sotto/linux/kernel                       # the kernel module, for the running kernel
cmake -S sotto/linux -B build && cmake --build build   # sotto-pw (needs libpipewire-0.3-dev)
build/sotto-pw -i 192.168.2.1 -o Desktop -n Mix  # "Sotto out" -> 192.168.2.1, "Sotto in" <- stream Mix
```

**Tests**, also run in CI:
- `kernel/vm-test.sh` loads the module only inside a throwaway QEMU VM. It checks playback,
  capture, capture with redundant copies, 30 open/close cycles and unload.
- `pipewire/container-test.sh` runs a real PipeWire daemon in a container. It plays into
  "Sotto out" and records from "Sotto in".

## Thanks
This is part of **Sotto** (the `sotto` repository links all of its repositories). VBAN is the
protocol of VB-Audio Software; Sotto is an independent implementation, not affiliated with
VB-Audio. The full list of sources and thanks (reference implementations, Monocypher, miniaudio,
Scream, Noise, the cacophony test vectors and the tools) is in the `sotto` repository's
ACKNOWLEDGEMENTS.md.
