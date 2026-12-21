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
    function command(args) {
        const task = $.NSTask.alloc.init, out = $.NSPipe.pipe, err = $.NSPipe.pipe;
        task.launchPath = '/opt/homebrew/bin/aerospace';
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
    const rows = JSON.parse(command(['list-windows', '--focused', '--json', '--format',
        '%{window-id} %{window-layout} %{app-pid} %{window-is-fullscreen}']));
    if (!rows.length) return;
    const selected = rows[0], id = selected['window-id'], pid = selected['app-pid'];
    if (selected['window-is-fullscreen']) throw Error('Leave fullscreen before toggling floating');
    // The frame comes from WindowServer by AeroSpace's window id. The app's
    // AXFocusedWindow is empty while the window floats, which broke unfloating.
    const cg = ObjC.deepUnwrap(ObjC.castRefToObject($.CGWindowListCopyWindowInfo($.kCGWindowListOptionIncludingWindow, id)))[0];
    if (!cg || cg.kCGWindowOwnerPID !== pid) throw Error('Window is gone; retry the float shortcut');
    const bounds = cg.kCGWindowBounds;
    const pos = [bounds.X, bounds.Y], size = [bounds.Width, bounds.Height];
    // Only floating needs the Accessibility window, to place it: the app's window
    // with the same frame, so a focus change in between cannot move another one.
    function accessibilityWindow() {
        const proc = Application('System Events').processes.whose({unixId: pid})[0];
        const same = w => {
            try {
                const p = w.position(), s = w.size();
                return [p[0] - pos[0], p[1] - pos[1], s[0] - size[0], s[1] - size[1]].every(d => Math.abs(d) <= 2);
            } catch (_) { return false; }
        };
        const win = proc.windows().find(same);
        if (!win) throw Error('Window focus changed; retry the float shortcut');
        return win;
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
        command(['layout', '--window-id', String(id), 'tiling']);
    } else {
        const frame = restoreFrame(cache[key], area, 0.8);
        const win = accessibilityWindow();
        command(['layout', '--window-id', String(id), 'floating']);
        win.position = [frame.x, frame.y];
        win.size = [frame.w, frame.h];
        win.position = [frame.x, frame.y];
    }
}

if (typeof module !== 'undefined') module.exports = {restoreFrame};
