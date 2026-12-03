local icons = require("icons")
local colors = require("colors")

local whitelist = { ["Spotify"] = true,
                    ["Psst"] = true,
                    ["psst-gui"] = true,
                    ["Music"] = true    };

-- Event-driven Now Playing bridge for macOS 15.4+ where SketchyBar's native
-- `media_change` event no longer receives MediaRemote updates.
sbar.add("event", "media_control_change")
sbar.exec("killall media_stream >/dev/null 2>&1; "
  .. "exec $CONFIG_DIR/helpers/event_providers/media_stream/bin/media_stream media_control_change")

local media_cmd = 'if command -v media-control >/dev/null 2>&1; then media-control %s; '
  .. 'elif [ -x /opt/homebrew/bin/media-control ]; then /opt/homebrew/bin/media-control %s; '
  .. 'else nowplaying-cli %s; fi'

local media_cover = sbar.add("item", {
  position = "right",
  background = {
    image = {
      string = "media.artwork",
      scale = 0.85,
    },
    color = colors.transparent,
  },
  label = { drawing = false },
  icon = { drawing = false },
  drawing = false,
  updates = true,
  popup = {
    align = "center",
    horizontal = true,
  }
})

local media_artist = sbar.add("item", {
  position = "right",
  drawing = false,
  padding_left = 3,
  padding_right = 0,
  width = 0,
  icon = { drawing = false },
  label = {
    width = 0,
    font = { size = 9 },
    color = colors.with_alpha(colors.white, 0.6),
    max_chars = 18,
    y_offset = 6,
  },
})

local media_title = sbar.add("item", {
  position = "right",
  drawing = false,
  padding_left = 3,
  padding_right = 0,
  icon = { drawing = false },
  label = {
    font = { size = 11 },
    width = 0,
    max_chars = 16,
    y_offset = -5,
  },
})

sbar.add("item", {
  position = "popup." .. media_cover.name,
  icon = { string = icons.media.back },
  label = { drawing = false },
  click_script = string.format(media_cmd, "previous-track", "previous-track", "previous"),
})
sbar.add("item", {
  position = "popup." .. media_cover.name,
  icon = { string = icons.media.play_pause },
  label = { drawing = false },
  click_script = string.format(media_cmd, "toggle-play-pause", "toggle-play-pause", "togglePlayPause"),
})
sbar.add("item", {
  position = "popup." .. media_cover.name,
  icon = { string = icons.media.forward },
  label = { drawing = false },
  click_script = string.format(media_cmd, "next-track", "next-track", "next"),
})

local interrupt = 0
local function animate_detail(detail)
  if (not detail) then interrupt = interrupt - 1 end
  if interrupt > 0 and (not detail) then return end

  sbar.animate("tanh", 30, function()
    media_artist:set({ label = { width = detail and "dynamic" or 0 } })
    media_title:set({ label = { width = detail and "dynamic" or 0 } })
  end)
end

local function apply_media(drawing, artist, title, artwork, scale)
  media_artist:set({ drawing = drawing, label = artist })
  media_title:set({ drawing = drawing, label = title })
  local cover_update = { drawing = drawing }
  if artwork and artwork ~= "" then
    cover_update.background = {
      image = {
        string = artwork,
        scale = scale or 0.5,
      },
      color = colors.transparent,
    }
  end
  media_cover:set(cover_update)

  if drawing then
    animate_detail(true)
    interrupt = interrupt + 1
    sbar.delay(5, animate_detail)
  else
    media_cover:set({ popup = { drawing = false } })
  end
end

media_cover:subscribe("media_control_change", function(env)
  local drawing = (env.PLAYING == "true")
  apply_media(drawing, env.ARTIST or "", env.TITLE or "", env.ARTWORK, 0.5)
end)

media_cover:subscribe("media_change", function(env)
  if whitelist[env.INFO.app] then
    local drawing = (env.INFO.state == "playing")
    apply_media(drawing, env.INFO.artist, env.INFO.title, "media.artwork", 0.85)
  end
end)

media_cover:subscribe("mouse.entered", function(env)
  interrupt = interrupt + 1
  animate_detail(true)
end)

media_cover:subscribe("mouse.exited", function(env)
  animate_detail(false)
end)

media_cover:subscribe("mouse.clicked", function(env)
  media_cover:set({ popup = { drawing = "toggle" }})
end)

media_title:subscribe("mouse.exited.global", function(env)
  media_cover:set({ popup = { drawing = false }})
end)
