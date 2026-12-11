#!/bin/bash


set -e

apt-get update
apt-get upgrade -y
apt-get install -y software-properties-common
apt-get update


apt-get -y install gettext openssh-server apache2 libapache2-mod-php php-xdebug php-mbstring php-yaml\
                   iputils-ping telnet composer esbuild inotify-tools \
                  php-bcmath php-bz2 php-curl php-exif php-ftp php-gd php-gmp php-http php-igbinary php-imagick php-intl php-ldap php-memcached php-mongodb php-msgpack php-mysql php-odbc php-pspell php-raphf php-readline php-redis php-snmp php-soap php-sockets php-sqlite3 php-ssh2 php-tidy php-xml php-xmlrpc php-xsl php-zip
# ssh2 is used for composer private repositories
# php8.1-raphf is used for pecl_http


# Install Node and NPM - See https://nodesource.com/products/distributions
# GNU coreutils is installed before the flavor build because uutils env fails under ARM64 QEMU.
curl -sL https://deb.nodesource.com/setup_25.x | sudo bash -
sudo apt-get install -y nodejs
sudo npm install -g npm yarn pnpm

# npm removed

# Sodium: Rising fatal errors:
# Removed: php-mcrypt => php-libsodium

# Install Pi and its image-managed extensions outside the mounted home directories.
npm install -g --prefix /usr --legacy-peer-deps \
    @earendil-works/pi-coding-agent \
    pi-smart-fetch \
    @apmantza/greedysearch-pi \
    pi-web-access \
    @juicesharp/rpiv-ask-user-question
sudo apt install -y ripgrep fd-find

# npm installs the real CLI at /usr/bin/pi. The launcher prepares the current
# user's settings after any home mount, without installing packages at runtime.
install -m 755 /kickstart/flavor/pi-launcher.sh /usr/local/bin/pi

# Smoke test with a fresh agent directory, as the runtime user and without a
# network/model request. Fail the image build if web_search is not active.
pi_test_dir=$(mktemp -d)
chown user "$pi_test_dir"
sudo -u user -H env PI_CODING_AGENT_DIR="$pi_test_dir" PI_OFFLINE=1 /usr/local/bin/pi list
sudo -u user -H env PI_CODING_AGENT_DIR="$pi_test_dir" PI_OFFLINE=1 \
    node --input-type=module <<'JS'
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import {
    createAgentSession, SessionManager,
} from '/usr/lib/node_modules/@earendil-works/pi-coding-agent/dist/index.js';

const dir = process.env.PI_CODING_AGENT_DIR;
const settings = JSON.parse(readFileSync(join(dir, 'settings.json'), 'utf8'));
assert.equal(settings.packages.length, 4);
for (const source of settings.packages) {
    assert.ok(source.startsWith('/usr/lib/node_modules/'), source);
    readFileSync(join(source, 'package.json'), 'utf8');
}
const web = JSON.parse(readFileSync(join(dir, 'web-search.json'), 'utf8'));
assert.equal(web.provider, 'openai');
assert.equal(web.toolActivation, 'eager');

const { session, extensionsResult } = await createAgentSession({
    cwd: dir,
    agentDir: dir,
    sessionManager: SessionManager.inMemory(),
});
try {
    assert.deepEqual(extensionsResult.errors, []);
    await session.bindExtensions({});
    assert.ok(session.getActiveToolNames().includes('web_search'),
        'pi-web-access: web_search is not active');
} finally {
    session.dispose();
}
JS
rm -rf -- "$pi_test_dir"

# Allow access to composer global install scripts
echo 'export PATH="$PATH:$WORKDIR/vendor/bin:/home/user/.config/composer/vendor/bin:$WORKDIR/node_modules/.bin:"' >> /etc/kick_bashrc.d/path

## Default: Enable apache2 Modules: Header, Rewrite
a2enmod headers
a2enmod rewrite

touch /home/user/.bashrc.kickstart
chmod 755 /home/user/.bashrc.kickstart

echo ". /home/user/.bashrc.kickstart" >> /home/user/.bashrc
echo 'export OPENAI_API_KEY="$(cat /var/run/secrets/open_ai 2>/dev/null || true)"' >> /home/user/.bashrc

## Ubuntu 23.04 -> change user ubuntu to uid 999
usermod -u 999 ubuntu

## configure sshd to allow empty passwords for user (to allow remote debugging for node, vite, etc.)
echo "PermitEmptyPasswords yes" >> /etc/ssh/sshd_config
echo "PasswordAuthentication yes" >> /etc/ssh/sshd_config
passwd -d user
