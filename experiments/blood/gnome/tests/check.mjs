import assert from 'node:assert/strict';
import {existsSync, readFileSync, writeFileSync} from 'node:fs';
import {dirname} from 'node:path';
import * as Main from 'resource:///org/gnome/shell/ui/main.js';
import Extension from './extension.js';

globalThis.global = {create_app_launch_context: () => null};
const here = dirname(new URL(import.meta.url).pathname);
const until = async (what, test) => {
    for (let i = 0; i < 200; i++) {
        if (test()) return;
        await new Promise(done => setTimeout(done, 20));
    }
    assert.fail(what);
};
const extension = new Extension();
extension.enable();
const [bar] = Main.chrome;
const button = Main.panel.statusArea['mluva-blood'];
const item = text => button.menu.items.find(i => i.label?.text === text);
const seen = phase => until(phase, () => button._seen !== phase && extension._icon.style_class.endsWith(`-${phase}`));

assert(!bar.visible && !bar.reactive && !bar.can_focus);
assert(!item('History').sensitive && item('Mluva is not running'));
await seen('idle');
assert(!bar.visible && item('Ready to dictate'));
for (const text of ['Start dictation', 'Latest dictation', 'History', 'Settings', 'Quit Mluva']) {
    assert(item(text).sensitive);
    item(text).activate();
    await new Promise(done => setTimeout(done, 60));
}
await until('words', () => existsSync(`${here}/words`) && readFileSync(`${here}/words`, 'utf8') === 'record\nlatest\nhistory\nsettings\nquit\n');
item('Open Mluva').activate();
assert.equal(globalThis.launched, 'cz.mluva.Blood.desktop');
writeFileSync(`${here}/next`, '');
await seen('recording');
const [row, detail, preview] = bar.children;
assert(bar.visible && bar.x > 0 && bar.y + bar.height < 720);
assert.deepEqual([row.children[1].text, row.children[2].text, row.children[4].text], ['Recording', '01:13', 'Copy only']);
assert.equal(row.children[3].children[2].height, 13);
assert.deepEqual([detail.text, preview.text], ['Listening · ElevenLabs', 'the words']);
assert(item('Stop dictation').sensitive);
await seen('processing');
assert(!item('Start dictation').sensitive && !row.children[2].visible);
await seen('copied');
assert(item('Copied.') && bar.visible);
await seen('error');
assert(item('Dictation needs attention') && button.accessible_name === 'Mluva Blood: Dictation needs attention');
await seen('stopped');
assert(!bar.visible && preview.text === '');
await seen('recording');
// The program ended; the bar goes, and the extension looks for it again.
await seen('stopped');
assert(!bar.visible && !item('Settings').sensitive);
await seen('recording');
extension.disable();
assert(globalThis.killed && bar.destroyed && button.destroyed);
console.log('The GNOME extension follows the app, speaks its words and cleans up.');
process.exit(0);
