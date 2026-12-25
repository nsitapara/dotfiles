-- Extra autostart processes.
-- o.launch_on_start("my-service")

-- Keyboard/mouse sharing with the Mac (headless; open the lan-mouse GUI to change settings)
-- Not autostarted: while running it churns InputCapture sessions, which can crash
-- xdg-desktop-portal ("EIS fd is not ready"). Start it from the Lan Mouse bar widget.
-- o.launch_on_start("lan-mouse daemon")
