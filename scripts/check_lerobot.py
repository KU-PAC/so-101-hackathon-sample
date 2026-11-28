#!/usr/bin/env python3
"""Offline smoke test: no robot, camera, Hub login or model download required."""

import os
from pathlib import Path
import platform
import shutil
import subprocess
import sys
import tempfile
from importlib.metadata import version


def main() -> None:
    if sys.version_info[:2] != (3, 12):
        raise RuntimeError("Python 3.12 is required for this setup.")

    # Keep DLL search handles alive until all decoders have been destroyed.
    dll_handles = []
    if sys.platform == "win32":
        for directory in os.environ.get("PATH", "").split(os.pathsep):
            if directory and Path(directory).is_dir():
                dll_handles.append(os.add_dll_directory(str(Path(directory).resolve())))

    import cv2
    import numpy as np
    import torch
    import torchvision
    import lerobot
    import rustypot
    import serial
    from lerobot.datasets.video_utils import (
        VideoDecoderCache,
        decode_video_frames,
        decode_video_frames_torchcodec,
    )
    from lerobot.utils.import_utils import get_safe_default_video_backend

    print(f"Python: {sys.version.split()[0]} / {platform.platform()}", flush=True)
    print(f"LeRobot: {version('lerobot')} ({lerobot.__file__})", flush=True)
    print(f"PyTorch: {torch.__version__}; torchvision: {torchvision.__version__}", flush=True)
    for name in ("numpy", "opencv-python-headless", "av", "rustypot", "pyserial"):
        print(f"  {name}: {version(name)}", flush=True)

    devices = ["cpu"]
    if torch.cuda.is_available():
        devices.append("cuda")
    if torch.backends.mps.is_available() and int(platform.mac_ver()[0].split(".")[0]) >= 15:
        devices.append("mps")
    for device in devices:
        x = torch.arange(4, dtype=torch.float32, device=device).reshape(2, 2)
        torch.testing.assert_close((x @ x).cpu(), torch.tensor([[2., 3.], [6., 11.]]))
        print(f"[OK] tensor computation: {device}", flush=True)

    image = np.zeros((32, 32, 3), dtype=np.uint8)
    if cv2.cvtColor(image, cv2.COLOR_BGR2RGB).shape != (32, 32, 3):
        raise RuntimeError("OpenCV conversion failed.")
    print("[OK] OpenCV / Feetech driver / serial imports", flush=True)

    ffmpeg = shutil.which("ffmpeg")
    if ffmpeg is None:
        raise RuntimeError("ffmpeg was not found on PATH. See README.md.")
    # Require TorchCodec on its supported platforms: do not hide a broken FFmpeg
    # installation behind LeRobot's automatic PyAV fallback.
    backend = get_safe_default_video_backend()
    pyav_only = (sys.platform == "darwin" and platform.machine() == "x86_64") or platform.machine() == "armv7l"
    if not pyav_only and backend != "torchcodec":
        raise RuntimeError("TorchCodec could not load. Check shared FFmpeg libraries and torch/torchcodec compatibility; see README.md.")
    with tempfile.TemporaryDirectory(prefix="lerobot-smoke-") as tmp:
        video = Path(tmp) / "sample.mp4"
        subprocess.run(
            [ffmpeg, "-hide_banner", "-loglevel", "error", "-y", "-f", "lavfi",
             "-i", "color=c=red:s=64x64:r=10:d=1", "-c:v", "mpeg4", "-pix_fmt", "yuv420p", str(video)],
            check=True, timeout=60,
        )
        # Windows cannot remove a temporary video while a cached decoder holds
        # its file open. Own and close the cache before leaving the directory.
        cache = VideoDecoderCache()
        try:
            if backend == "torchcodec":
                frames = decode_video_frames_torchcodec(video, [0.0, 0.2], tolerance_s=0.05, decoder_cache=cache)
            else:
                frames = decode_video_frames(video, [0.0, 0.2], tolerance_s=0.05, backend=backend)
        finally:
            cache.clear()
        if tuple(frames.shape) != (2, 3, 64, 64) or not torch.isfinite(frames).all():
            raise RuntimeError(f"Invalid decoded frames: {frames.shape}")
        if not (frames[:, 0].mean() > 0.8 and frames[:, 1:].mean() < 0.2):
            raise RuntimeError("Decoded video does not contain the expected red frames.")
    print(f"[OK] LeRobot video decoding: {backend}", flush=True)

    # Use this interpreter so an activated environment cannot select a different CLI.
    subprocess.run([sys.executable, "-m", "lerobot.scripts.lerobot_info"], check=True, timeout=120)
    print("[OK] LeRobot smoke test passed (no hardware connected).", flush=True)


if __name__ == "__main__":
    main()
