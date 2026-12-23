return function(options)
    options = options or {}
    local screenshot = options.screenshot or '~/dotnix/scripts/screenshot.sh'
    local mainMod = "ALT"
    local subMod = "SUPER"

    -- Terminal
    hl.bind(mainMod .. "+Return", hl.dsp.exec_cmd("kitty"))

    -- walker
    hl.bind(mainMod .. "+R", hl.dsp.exec_cmd("wofi --show drun"))

    -- File manager
    hl.bind(mainMod .. "+E", hl.dsp.exec_cmd("nemo"))

    -- Window focus
    hl.bind(mainMod .. "+L", hl.dsp.focus({ direction = "right" }))
    hl.bind(mainMod .. "+K", hl.dsp.focus({ direction = "up" }))
    hl.bind(mainMod .. "+J", hl.dsp.focus({ direction = "down" }))
    hl.bind(mainMod .. "+H", hl.dsp.focus({ direction = "left" }))

    -- Window move
    hl.bind(mainMod .. "+SHIFT+L", hl.dsp.window.move({ direction = "right" }))
    hl.bind(mainMod .. "+SHIFT+K", hl.dsp.window.move({ direction = "up" }))
    hl.bind(mainMod .. "+SHIFT+J", hl.dsp.window.move({ direction = "down" }))
    hl.bind(mainMod .. "+SHIFT+H", hl.dsp.window.move({ direction = "left" }))

    -- Window kill
    hl.bind(mainMod .. "+Q", hl.dsp.window.close())

    -- Lock screen
    hl.bind(mainMod .. "+F11", hl.dsp.exec_cmd("hyprlock --no-fade-in"))

    -- Full screen
    hl.bind(mainMod .. "+F", hl.dsp.window.fullscreen())

    -- Toggle floating
    hl.bind(mainMod .. "+SHIFT+F", hl.dsp.window.float({ action = "toggle" }))

    -- Workspace switch
    for i = 1, 9 do
        hl.bind(mainMod .. "+" .. i, hl.dsp.focus({ workspace = i }))
    end
    hl.bind(mainMod .. "+0", hl.dsp.focus({ workspace = 10 }))

    hl.bind(subMod .. "+L", hl.dsp.focus({ workspace = "+1" }))
    hl.bind(subMod .. "+H", hl.dsp.focus({ workspace = "-1" }))

    -- Move window across workspace
    for i = 1, 9 do
        hl.bind(mainMod .. "+SHIFT+" .. i, hl.dsp.window.move({ workspace = i }))
    end
    hl.bind(mainMod .. "+SHIFT+0", hl.dsp.window.move({ workspace = 10 }))

    hl.bind(mainMod .. "+" .. subMod .. "+L", hl.dsp.window.move({ workspace = "+1" }))
    hl.bind(mainMod .. "+" .. subMod .. "+H", hl.dsp.window.move({ workspace = "-1" }))

    -- Functional Keys
    hl.bind("XF86AudioRaiseVolume", hl.dsp.exec_cmd("wpctl set-volume @DEFAULT_AUDIO_SINK@ 10%+"))
    hl.bind("XF86AudioLowerVolume", hl.dsp.exec_cmd("wpctl set-volume @DEFAULT_AUDIO_SINK@ 10%-"))
    hl.bind("CTRL+F3", hl.dsp.exec_cmd("wpctl set-volume @DEFAULT_AUDIO_SINK@ 10%+"))
    hl.bind("CTRL+F2", hl.dsp.exec_cmd("wpctl set-volume @DEFAULT_AUDIO_SINK@ 10%-"))
    hl.bind("CTRL+SHIFT+XF86AudioRaiseVolume", hl.dsp.exec_cmd("wpctl set-volume @DEFAULT_AUDIO_SINK@ 1%+"))
    hl.bind("CTRL+SHIFT+XF86AudioLowerVolume", hl.dsp.exec_cmd("wpctl set-volume @DEFAULT_AUDIO_SINK@ 1%-"))
    hl.bind("SHIFT+F3", hl.dsp.exec_cmd("wpctl set-volume @DEFAULT_AUDIO_SINK@ 1%+"))
    hl.bind("SHIFT+F2", hl.dsp.exec_cmd("wpctl set-volume @DEFAULT_AUDIO_SINK@ 1%-"))
    hl.bind("XF86AudioMicMute", hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle"))
    hl.bind("F1", hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle"))
    hl.bind("F7", hl.dsp.exec_cmd("brightnessctl set 5%-"))
    hl.bind("F8", hl.dsp.exec_cmd("brightnessctl set +5%"))
    hl.bind("SHIFT+F7", hl.dsp.exec_cmd("brightnessctl set 1%-"))
    hl.bind("SHIFT+F8", hl.dsp.exec_cmd("brightnessctl set +1%"))

    -- Sway-NC
    hl.bind(mainMod .. "+N", hl.dsp.exec_cmd("swaync-client -t"))

    -- Google
    hl.bind(mainMod .. "+G", hl.dsp.exec_cmd("google-chrome-stable"))
    hl.bind(mainMod .. "+U", hl.dsp.exec_cmd('google-chrome-stable --profile-directory="Default"')) -- work profile
    hl.bind(mainMod .. "+SHIFT+U", hl.dsp.exec_cmd('google-chrome-stable --profile-directory="Profile 7"')) -- university profile
    hl.bind(mainMod .. "+I", hl.dsp.exec_cmd('google-chrome-stable --profile-directory="Profile 1"')) -- main profile

    -- Screen shortcuts
    hl.bind(mainMod .. "+Print", hl.dsp.exec_cmd(screenshot .. " whole"))
    hl.bind(mainMod .. "+F6", hl.dsp.exec_cmd(screenshot .. " selection"))
    -- Recording (press again to stop): region / window / monitor
    hl.bind(mainMod .. "+F9", hl.dsp.exec_cmd("hypr-record region"))
    hl.bind(mainMod .. "+SHIFT+F9", hl.dsp.exec_cmd("hypr-record window"))
    hl.bind(mainMod .. "+CTRL+F9", hl.dsp.exec_cmd("hypr-record monitor"))

    -- WireGuard
    hl.bind(mainMod .. "+F12", hl.dsp.exec_cmd("~/dotnix/scripts/toggleVPN.sh"))
end
