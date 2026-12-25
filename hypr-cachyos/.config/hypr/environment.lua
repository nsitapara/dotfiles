-- NVIDIA (RTX 3070). Cursor and Qt variables come from ~/.config/uwsm/env.
hl.env("NVD_BACKEND", "direct")
hl.env("LIBVA_DRIVER_NAME", "nvidia")
hl.env("__GLX_VENDOR_LIBRARY_NAME", "nvidia")
-- GTK's Vulkan renderer can leave GTK4 apps blank on NVIDIA.
hl.env("GSK_RENDERER", "gl")

hl.config({
  xwayland = { force_zero_scaling = true },
  ecosystem = { no_update_news = true, no_donation_nag = true },
})
