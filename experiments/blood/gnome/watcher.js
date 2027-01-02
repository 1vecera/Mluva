// Follows the app through `mluva-blood watch --overlay`, which prints one line of JSON for every change.

import Gio from 'gi://Gio';
import GLib from 'gi://GLib';

const PHASES = new Set(['idle', 'preparing', 'recording', 'processing', 'copied', 'error']);

// The installer writes the full path here.
const PROGRAM = 'mluva-blood';

/** Runs one word of the program. */
export function say(word) {
    try {
        Gio.Subprocess.new([PROGRAM, word], Gio.SubprocessFlags.STDOUT_SILENCE | Gio.SubprocessFlags.STDERR_SILENCE);
    } catch (error) {
        console.error(`Mluva Blood: ${error.message}`);
    }
}

const bounded = (value, limit) => String(value ?? '').replace(/\s+/g, ' ').trim().slice(0, limit);

/** One line as a safe state. A broken line or an unknown phase counts as stopped. */
export function read(line) {
    let said = {};
    try {
        said = JSON.parse(line) || {};
    } catch {}
    return {
        phase: PHASES.has(said.phase) ? said.phase : 'stopped',
        elapsed: Number.isInteger(said.elapsed) ? Math.max(0, Math.min(86400, said.elapsed)) : 0,
        level: Number.isFinite(said.level) ? Math.max(0, Math.min(1, said.level)) : 0,
        detail: bounded(said.detail, 80),
        route: bounded(said.route, 48),
        preview: bounded(said.preview, 180),
        delivery: bounded(said.delivery, 48),
    };
}

export class Watcher {
    constructor(hear) {
        this._hear = hear;
        this._cancel = new Gio.Cancellable();
        this._start();
    }

    stop() {
        this._cancel.cancel();
        if (this._again)
            GLib.source_remove(this._again);
        this._again = 0;
        this._process?.force_exit();
        this._process = null;
    }

    _start() {
        try {
            this._process = Gio.Subprocess.new([PROGRAM, 'watch', '--overlay'], Gio.SubprocessFlags.STDOUT_PIPE);
            this._lines = new Gio.DataInputStream({base_stream: this._process.get_stdout_pipe()});
            this._next();
        } catch {
            this._later();
        }
    }

    _next() {
        this._lines.read_line_async(GLib.PRIORITY_DEFAULT, this._cancel, (stream, result) => {
            let line = null;
            try {
                [line] = stream.read_line_finish_utf8(result);
            } catch {}
            if (this._cancel.is_cancelled())
                return;
            if (line === null) {
                this._later();
                return;
            }
            this._hear(read(line));
            this._next();
        });
    }

    // The program is missing or ended; look again in a while.
    _later() {
        this._process = null;
        this._hear(read(''));
        this._again = GLib.timeout_add_seconds(GLib.PRIORITY_DEFAULT, 2, () => {
            this._again = 0;
            this._start();
            return GLib.SOURCE_REMOVE;
        });
    }
}
