#!/bin/bash

set -e

# Configure the invoking user, not the image-build user's home. In particular,
# never copy root-owned settings over a mounted development home.
node --input-type=commonjs - "$@" <<'JS'
const { existsSync, mkdirSync, mkdtempSync, readFileSync, renameSync,
    rmSync, writeFileSync } = require('node:fs');
const { homedir, userInfo } = require('node:os');
const { dirname, join, resolve } = require('node:path');

const home = homedir();
const args = process.argv.slice(2);
let explicitDir = process.env.PI_CODING_AGENT_DIR;
for (let i = 0; i < args.length && args[i] !== '--'; i++) {
    if (args[i] === '--agent-dir' && args[i + 1]) explicitDir = args[++i];
}
const expand = path => resolve(path === '~' ? home :
    path.startsWith('~/') ? join(home, path.slice(2)) : path);
const agentDir = explicitDir ? expand(explicitDir) : join(home, '.pi', 'agent');

function readObject(file) {
    try {
        const value = JSON.parse(readFileSync(file, 'utf8'));
        if (!value || Array.isArray(value) || typeof value !== 'object') {
            throw new Error('Expected a JSON object');
        }
        return value;
    } catch (error) {
        if (error.code === 'ENOENT') return {};
        throw new Error('Cannot read Pi configuration ' + file + ': ' + error.message);
    }
}

function update(file, current, next) {
    if (JSON.stringify(current) === JSON.stringify(next)) return;
    mkdirSync(dirname(file), { recursive: true, mode: 0o700 });
    const tempDir = mkdtempSync(join(dirname(file), '.kickstart-pi-'));
    try {
        const temp = join(tempDir, 'config.json');
        writeFileSync(temp, JSON.stringify(next, null, 2) + '\n', { mode: 0o600 });
        renameSync(temp, file);
    } finally {
        rmSync(tempDir, { recursive: true, force: true });
    }
}

const names = [
    'pi-smart-fetch',
    '@apmantza/greedysearch-pi',
    'pi-web-access',
    '@juicesharp/rpiv-ask-user-question',
];
const installed = new Map(names.map(name => [name, join('/usr/lib/node_modules', name)]));
for (const path of installed.values()) {
    if (!existsSync(join(path, 'package.json'))) {
        throw new Error('Missing image-managed Pi package: ' + path);
    }
}

const settingsPath = join(agentDir, 'settings.json');
const current = readObject(settingsPath);
const packages = [];
const seen = new Set();
if (current.packages !== undefined && !Array.isArray(current.packages)) {
    throw new Error('Expected packages array in ' + settingsPath);
}
// Migrate old npm declarations to local image paths, retaining resource filters.
// Absolute local package paths are loaded directly by Pi, without npm installs.
for (const entry of current.packages ?? []) {
    const source = typeof entry === 'string' ? entry : entry.source;
    const match = names.find(name => source === installed.get(name) ||
        source === 'npm:' + name ||
        (typeof source === 'string' && source.startsWith('npm:' + name + '@')));
    if (!match) {
        packages.push(entry);
    } else if (!seen.has(match)) {
        const path = installed.get(match);
        packages.push(typeof entry === 'string' ? path : { ...entry, source: path });
        seen.add(match);
    }
}
for (const [name, path] of installed) {
    if (!seen.has(name)) packages.push(path);
}

update(settingsPath, current, {
    defaultProvider: 'openai',
    defaultModel: 'gpt-6.2-sol',
    defaultThinkingLevel: 'low',
    // Retain the previous development-user default; do not extend auto-trust to root.
    ...(userInfo().username === 'user' ? { defaultProjectTrust: 'always' } : {}),
    ...current,
    packages,
});

// Match pi-web-access's config lookup, including existing XDG/legacy settings.
const legacyDir = join(home, '.pi');
const xdgDir = process.env.XDG_CONFIG_HOME && join(process.env.XDG_CONFIG_HOME, 'pi');
const preferredDir = xdgDir || agentDir;
const webDir = explicitDir ? agentDir :
    existsSync(join(preferredDir, 'web-search.json')) ? preferredDir :
    existsSync(join(legacyDir, 'web-search.json')) ? legacyDir : preferredDir;
const webPath = join(webDir, 'web-search.json');
const web = readObject(webPath);
update(webPath, web, {
    provider: 'openai',
    toolActivation: web.toolExposure === 'deferred' ? 'auto' : 'eager',
    ...web,
});
JS

# The user's .bashrc may also have been hidden by the home mount.
if [ -z "${OPENAI_API_KEY:-}" ] && [ -r /var/run/secrets/open_ai ]; then
    export OPENAI_API_KEY="$(cat /var/run/secrets/open_ai)"
fi

exec /usr/bin/pi "$@"
