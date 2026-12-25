// Keep restoreFrame in sync with wm-float.py; parity is checked by tests.
function valid(frame) {
    return frame && ['x', 'y', 'w', 'h'].every(k => Number.isFinite(frame[k])) && frame.w > 0 && frame.h > 0;
}

function restoreFrame(saved, area, scale) {
    if (!saved || !valid(saved.frame) || !valid(saved.area)) {
        const w = area.w * scale, h = area.h * scale;
        return {x: Math.round(area.x + (area.w - w)/2), y: Math.round(area.y + (area.h - h)/2),
                w: Math.round(w), h: Math.round(h)};
    }
    const f = saved.frame, old = saved.area;
    const w = Math.min(f.w, area.w), h = Math.min(f.h, area.h);
    const x = area.x + (f.x - old.x) * area.w / old.w;
    const y = area.y + (f.y - old.y) * area.h / old.h;
    return {x: Math.round(Math.max(area.x, Math.min(x, area.x + area.w - w))),
            y: Math.round(Math.max(area.y, Math.min(y, area.y + area.h - h))), w: Math.round(w), h: Math.round(h)};
}

function run() {
    ObjC.import('Cocoa');
    ObjC.import('CoreGraphics');
    function command(args, path) {
        const task = $.NSTask.alloc.init, out = $.NSPipe.pipe, err = $.NSPipe.pipe;
        task.launchPath = path || '/opt/homebrew/bin/aerospace';
        task.arguments = args;
        task.standardOutput = out; task.standardError = err;
        task.launch;
        const data = out.fileHandleForReading.readDataToEndOfFile;
        task.waitUntilExit;
        if (task.terminationStatus !== 0) {
            const message = $.NSString.alloc.initWithDataEncoding(err.fileHandleForReading.readDataToEndOfFile, $.NSUTF8StringEncoding).js;
            throw Error(message || 'AeroSpace command failed');
        }
        return $.NSString.alloc.initWithDataEncoding(data, $.NSUTF8StringEncoding).js;
    }
    // In one step with what it does to the other tiles, so they move once.
    const place = action => command([$.NSHomeDirectory().js + '/dotfiles/aerospace-place.py', action, String(id)], '/usr/bin/python3');
    const rows = JSON.parse(command(['list-windows', '--focused', '--json', '--format',
        '%{window-id} %{window-layout} %{app-pid} %{window-is-fullscreen}']));
    if (!rows.length) return;
    const selected = rows[0], id = selected['window-id'], pid = selected['app-pid'];
    if (selected['window-is-fullscreen']) throw Error('Leave fullscreen before toggling floating');
    // The frame comes from WindowServer by AeroSpace's window id. The app's
    // AXFocusedWindow is empty while the window floats, which broke unfloating.
    function currentFrame() {
        const cg = ObjC.deepUnwrap(ObjC.castRefToObject($.CGWindowListCopyWindowInfo($.kCGWindowListOptionIncludingWindow, id)))[0];
        if (!cg || cg.kCGWindowOwnerPID !== pid) throw Error('Window is gone; retry the float shortcut');
        const b = cg.kCGWindowBounds;
        return {pos: [b.X, b.Y], size: [b.Width, b.Height]};
    }
    const {pos, size} = currentFrame();
    // Only floating needs the Accessibility window, to place it: the app's window
    // with the frame WindowServer reports for this id right now, so a focus change
    // in between cannot move another one. Floating changes the frame, so after it
    // the frame is read again, retrying while AeroSpace settles it.
    function accessibilityWindow() {
        const proc = Application('System Events').processes.whose({unixId: pid})[0];
        for (let attempt = 0; attempt < 10; attempt++) {
            const now = currentFrame();
            const same = w => {
                try {
                    const p = w.position(), s = w.size();
                    return [p[0] - now.pos[0], p[1] - now.pos[1], s[0] - now.size[0], s[1] - now.size[1]]
                        .every(d => Math.abs(d) <= 2);
                } catch (_) { return false; }
            };
            const win = proc.windows().find(same);
            if (win) return win;
            delay(0.05);
        }
        throw Error('Window focus changed; retry the float shortcut');
    }
    const primaryH = $.NSScreen.screens.js[0].frame.size.height;
    const cx = pos[0] + size[0]/2, cy = primaryH - pos[1] - size[1]/2;
    const screen = $.NSScreen.screens.js.find(s => {
        const f = s.frame;
        return cx >= f.origin.x && cx < f.origin.x + f.size.width && cy >= f.origin.y && cy < f.origin.y + f.size.height;
    });
    if (!screen) throw Error('Window monitor is unavailable');
    const sf = screen.frame;
    const inset = /built-in/i.test(screen.localizedName.js) ? 16 : 50;
    const area = {x: sf.origin.x + 10, y: primaryH - sf.origin.y - sf.size.height + inset,
                  w: sf.size.width - 20, h: sf.size.height - inset - 8};
    const directory = $.NSHomeDirectory().js + '/.local/state/dotfiles-wm';
    const path = directory + '/float-frames.json';
    let cache = {};
    try {
        cache = JSON.parse($.NSString.stringWithContentsOfFileEncodingError(path, $.NSUTF8StringEncoding, null).js);
        if (!cache || Array.isArray(cache) || typeof cache !== 'object') cache = {};
    } catch (_) { cache = {}; }
    Object.keys(cache).forEach(k => {
        if (!cache[k] || typeof cache[k] !== 'object' || !Number.isFinite(cache[k].at)) delete cache[k];
    });
    const key = pid + ':' + id;
    if (selected['window-layout'] === 'floating') {
        cache[key] = {frame: {x:pos[0], y:pos[1], w:size[0], h:size[1]}, area:area, at:Date.now()/1000};
        Object.keys(cache).sort((a,b) => (cache[a].at || 0) - (cache[b].at || 0)).slice(0, -200).forEach(k => delete cache[k]);
        // $() is nil. A JavaScript null arrives as NSNull, which crashed every unfloat.
        $.NSFileManager.defaultManager.createDirectoryAtPathWithIntermediateDirectoriesAttributesError(directory, true, $(), $());
        if (!$(JSON.stringify(cache)).writeToFileAtomicallyEncodingError(path, true, $.NSUTF8StringEncoding, null)) {
            throw Error('Could not save floating window position');
        }
        place('tile');
    } else {
        const frame = restoreFrame(cache[key], area, 0.8);
        accessibilityWindow();  // confirm the window before changing anything
        place('float');
        // System Events' handle goes stale once AeroSpace floats the window
        // ("Can't get object"), so look the window up again to place it.
        const win = accessibilityWindow();
        win.position = [frame.x, frame.y];
        win.size = [frame.w, frame.h];
        // Resizing stales the handle again. The second position pass only
        // corrects apps that move while resizing, so look the window up afresh
        // and don't fail the toggle over it.
        try { accessibilityWindow().position = [frame.x, frame.y]; } catch (_) {}
    }
}

if (typeof module !== 'undefined') module.exports = {restoreFrame};
