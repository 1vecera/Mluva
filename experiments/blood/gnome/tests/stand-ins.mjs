// Gives the extension small stand-ins for the modules that only GNOME Shell has.
const actor = `
class Actor {
    constructor(given = {}) { Object.assign(this, {visible: true, width: 400, height: 90, children: [], clutter_text: {}, sensitive: true}, given); }
    add_child(c) { this.children.push(c); }
    connect() { return 1; }
    disconnect() {}
    show() { this.visible = true; }
    hide() { this.visible = false; }
    set_position(x, y) { this.x = x; this.y = y; }
    setSensitive(on) { this.sensitive = on; }
    destroy() { this.destroyed = true; }
}`;
const modules = {
    'gi://Clutter': 'export default {Orientation: {VERTICAL: 1}, ActorAlign: {START: 0, CENTER: 1}};',
    'gi://Pango': 'export default {EllipsizeMode: {START: 1, END: 3}};',
    'gi://St': `${actor} export default {BoxLayout: Actor, Icon: Actor, Label: Actor, Widget: Actor};`,
    'gi://GLib': `export default {PRIORITY_DEFAULT: 0, SOURCE_REMOVE: false,
        source_remove: id => clearTimeout(globalThis.timers[id]),
        timeout_add_seconds: (_p, s, f) => (globalThis.timers ??= [null]).push(setTimeout(f, s * 1000)) - 1};`,
    'gi://Gio': `import {spawn} from 'node:child_process'; import {createInterface} from 'node:readline';
        class Subprocess {
            static new(args, flags) { const p = new Subprocess(); p.child = spawn(args[0], args.slice(1)); p.child.on('error', () => {}); return p; }
            get_stdout_pipe() { return this.child.stdout; }
            force_exit() { globalThis.killed = true; this.child.kill('SIGKILL'); }
        }
        class DataInputStream {
            constructor({base_stream}) { this.lines = createInterface({input: base_stream})[Symbol.asyncIterator](); }
            read_line_async(_p, _c, done) { this.lines.next().then(({value, done: end}) => done(this, [end ? null : value, 0])); }
            read_line_finish_utf8(result) { return result; }
        }
        class Cancellable { cancel() { this.off = true; } is_cancelled() { return Boolean(this.off); } }
        export default {Subprocess, DataInputStream, Cancellable, SubprocessFlags: {STDOUT_PIPE: 1, STDOUT_SILENCE: 2, STDERR_SILENCE: 4},
            FileIcon: class {}, File: {new_for_path: p => p}, DesktopAppInfo: {new: id => ({launch: () => { globalThis.launched = id; }})}};`,
    'resource:///org/gnome/shell/extensions/extension.js': 'export class Extension { path = "/nowhere"; }',
    'resource:///org/gnome/shell/ui/main.js': `export const chrome = []; export const panel = {statusArea: {}, addToStatusArea(n, i) { this.statusArea[n] = i; }};
        export const layoutManager = {primaryMonitor: {x: 0, y: 0, width: 1280, height: 720}, addChrome: a => chrome.push(a), connect: () => 1, disconnect() {}};`,
    'resource:///org/gnome/shell/ui/popupMenu.js': `${actor}
        export class PopupMenuItem extends Actor { constructor(text) { super(); this.label = {text}; } }
        export class PopupSeparatorMenuItem extends Actor {}`,
    'resource:///org/gnome/shell/ui/panelMenu.js': `${actor}
        export class Button extends Actor { menu = {items: [], addMenuItem(i) { this.items.push(i); },
            addAction(text, activate) { const i = new Actor({label: {text}, activate}); this.items.push(i); return i; }}; }`,
};
export function resolve(name, context, next) {
    return name in modules ? {url: `data:text/javascript,${encodeURIComponent(modules[name])}`, shortCircuit: true} : next(name, context);
}
