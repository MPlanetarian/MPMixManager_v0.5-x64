#!/usr/bin/env python3
"""MP_Liquid_Visualizer — Native 3D Audio-Reactive Visualizer for MP Liquid Audio Player.

Renders through Apple Metal on macOS, Vulkan elsewhere, or OpenGL when neither
is available; ``--backend`` overrides the choice.
Built for a borderless window: 1094x734 on macOS, the Liquid Player size on Linux, 700x700 elsewhere.
First Preset: "Cosmic Dreamworlds (Liquid)"
Exclusively inspired by MPlanetarian - Cosmic Dreamworlds [Deluxe Edition] cover art
(https://mplanetarian.bandcamp.com/album/mplanetarian-cosmic-dreamworlds-deluxe-edition)
with strictly ONE Bandcamp cover per preset.

Core Behavior:
- Continually generates 3D geometry that connects and moves to the music currently playing.
- When music is paused or stopped, 3D generation freezes in-place and waits for the user
  to press Play on the audio player.
- The user cannot change how the visualizer looks; they can only select different presets.
- Fixed borderless window by default: 1094x734 on macOS and the same size as the Liquid Player on Linux, and 700x700 elsewhere (press 'z' / 'Z' inside the window to cycle fullscreen -> half the MP Liquid Player -> the exact size and position the window had when you first pressed Z; double-click the window to toggle fullscreen), no scrollbar, zero text overlay ever displayed.
- Closes immediately when the user presses Escape or 'q'.
"""

from __future__ import annotations

import sys
from pathlib import Path

_MP_HERE = Path(__file__).resolve().parent
ROOT = _MP_HERE.parent if _MP_HERE.name == "scripts" else _MP_HERE
if str(ROOT) not in sys.path:
    sys.path.insert(0, str(ROOT))
if str(ROOT / "scripts") not in sys.path:
    sys.path.insert(0, str(ROOT / "scripts"))

from scripts.mp_liquid_visualizer_vulkan import (  # noqa: E402
    FOUR_K_MIN_HEIGHT,
    FOUR_K_MIN_WIDTH,
    RENDER_1080P_HEIGHT,
    RENDER_1080P_WIDTH,
    VISUALIZER_PRESETS,
    WINDOW_HEIGHT,
    WINDOW_WIDTH,
    AudioTelemetryBridge,
    LiquidVisualizerVulkanRenderer,
    VisualizerUBO,
    get_active_preset,
    is_apple_silicon,
    is_macos,
    is_windows,
    is_windows_10_or_11,
    load_glfw_dll,
    ensure_macos_vulkan_loader,
    load_vulkan_dll,
    main,
    run_self_test,
    run_visualizer,
    save_active_preset,
    save_png,
)

__all__ = [
    "VISUALIZER_PRESETS",
    "WINDOW_WIDTH",
    "WINDOW_HEIGHT",
    "RENDER_1080P_WIDTH",
    "RENDER_1080P_HEIGHT",
    "FOUR_K_MIN_WIDTH",
    "FOUR_K_MIN_HEIGHT",
    "AudioTelemetryBridge",
    "LiquidVisualizerVulkanRenderer",
    "VisualizerUBO",
    "get_active_preset",
    "save_active_preset",
    "save_png",
    "run_self_test",
    "run_visualizer",
    "main",
    "is_windows",
    "is_windows_10_or_11",
    "is_macos",
    "is_apple_silicon",
    "load_glfw_dll",
    "ensure_macos_vulkan_loader",
    "load_vulkan_dll",
]

if __name__ == "__main__":
    ensure_macos_vulkan_loader()
    raise SystemExit(main())
