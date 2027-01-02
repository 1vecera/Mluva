// The panel menu runs words of the program; the bar at the bottom only shows and never takes focus.

import Gio from 'gi://Gio';
import St from 'gi://St';
import {Extension} from 'resource:///org/gnome/shell/extensions/extension.js';
import * as Main from 'resource:///org/gnome/shell/ui/main.js';
import * as PanelMenu from 'resource:///org/gnome/shell/ui/panelMenu.js';
import * as PopupMenu from 'resource:///org/gnome/shell/ui/popupMenu.js';

import {RecordingOverlay} from './recordingOverlay.js';
import {Watcher, say} from './watcher.js';

export default class MluvaBloodStatusExtension extends Extension {
    enable() {
        this._indicator = new PanelMenu.Button(0.0, 'Mluva Blood');
        this._icon = new St.Icon({
            gicon: new Gio.FileIcon({file: Gio.File.new_for_path(`${this.path}/mluva-symbolic.svg`)}),
            style_class: 'system-status-icon',
        });
        this._indicator.add_child(this._icon);
        const menu = this._indicator.menu;
        this._status = new PopupMenu.PopupMenuItem('Mluva is not running', {reactive: false});
        menu.addMenuItem(this._status);
        menu.addMenuItem(new PopupMenu.PopupSeparatorMenuItem());
        this._record = menu.addAction('Start dictation', () => say('record'));
        this._latest = menu.addAction('Latest dictation', () => say('latest'));
        this._history = menu.addAction('History', () => say('history'));
        menu.addAction('Open Mluva', () => {
            const app = Gio.DesktopAppInfo.new('cz.mluva.Blood.desktop');
            app?.launch([], global.create_app_launch_context(0, -1));
        });
        menu.addMenuItem(new PopupMenu.PopupSeparatorMenuItem());
        this._settings = menu.addAction('Settings', () => say('settings'));
        this._quit = menu.addAction('Quit Mluva', () => say('quit'));
        Main.panel.addToStatusArea('mluva-blood', this._indicator);
        this._overlay = new RecordingOverlay();
        this._show({phase: 'stopped'});
        this._watcher = new Watcher(state => this._show(state));
    }

    _show(state) {
        const phase = state.phase;
        const running = phase !== 'stopped';
        for (const item of [this._record, this._latest, this._history, this._settings, this._quit])
            item.setSensitive(running);
        const labels = {
            stopped: 'Mluva is not running', idle: 'Ready to dictate', preparing: 'Preparing microphone…',
            recording: 'Recording', processing: 'Processing…', copied: state.detail || 'Text copied',
            error: 'Dictation needs attention',
        };
        this._status.label.text = labels[phase];
        this._record.label.text = phase === 'recording' ? 'Stop dictation'
            : phase === 'preparing' ? 'Cancel preparation' : 'Start dictation';
        this._record.setSensitive(running && phase !== 'processing');
        this._icon.style_class = `system-status-icon mluva-panel-${phase}`;
        this._indicator.accessible_name = `Mluva Blood: ${this._status.label.text}`;
        this._overlay.show(state);
    }

    disable() {
        this._watcher.stop();
        this._watcher = null;
        this._overlay.destroy();
        this._overlay = null;
        this._indicator.destroy();
        this._indicator = null;
    }
}
