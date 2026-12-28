# macOS tunnel terminal

A Fallout-inspired hacking terminal: the rounded green CRT in [the screen reference](image.png) set into the worn metal housing of [the hardware reference](image%20copy.png).

- **Screen:** Green monospace text, subtle scanlines, and a scrollable tunnel list with a slim green vertical scrollbar. Show `CORE` and `TUN` on/off states inside the display.
- **Housing:** Put green, yellow, and red status lights and a physical-style on/off switch along the top or side of the metal bezel. Decide on additional buttons later.
- **Assets:** Use hand-sourced textures or styled views, not AI-generated assets.

## Tunnel test feedback

- Show `n/nn tunnels tested` on both the terminal screen and in the CLI. Count every completed test, including failures, and update the count as results arrive.
- Keep routine CLI output and the app screen free of repetitive Xray deprecation warnings (Shadowsocks, Trojan, VMess, and WebSocket transport). Keep actual tunnel failures and other actionable diagnostics visible.
