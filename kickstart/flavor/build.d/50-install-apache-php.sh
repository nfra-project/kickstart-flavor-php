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

# Install PI Coding Agent and its extensions globally in the image.
npm install -g @earendil-works/pi-coding-agent
sudo apt install -y ripgrep fd-find
npm install -g --legacy-peer-deps \
    pi-smart-fetch \
    @apmantza/greedysearch-pi \
    pi-web-access \
    @juicesharp/rpiv-ask-user-question

# Register the preinstalled package directories in Pi's normal user settings.
# Local package paths are loaded directly, without npm installation at startup.
pi_npm_root=$(npm root -g)
for pi_user in root user; do
    sudo -u "$pi_user" -H node - "$pi_npm_root" "$pi_user" <<'JS'
const fs = require('node:fs');
const { join } = require('node:path');
const [npmRoot, user] = process.argv.slice(2);
const dir = join(require('node:os').homedir(), '.pi', 'agent');
fs.mkdirSync(dir, { recursive: true, mode: 0o700 });

function read(name) {
    try {
        return JSON.parse(fs.readFileSync(join(dir, name), 'utf8'));
    } catch (error) {
        if (error.code === 'ENOENT') return {};
        throw error;
    }
}

function write(name, config) {
    fs.writeFileSync(join(dir, name), JSON.stringify(config, null, 2) + '\n', { mode: 0o600 });
}

const settings = read('settings.json');
const names = [
    'pi-smart-fetch',
    '@apmantza/greedysearch-pi',
    'pi-web-access',
    '@juicesharp/rpiv-ask-user-question',
];
const packages = [...(settings.packages ?? [])];
for (const name of names) {
    const path = join(npmRoot, name);
    const index = packages.findIndex(entry => {
        const source = typeof entry === 'string' ? entry : entry.source;
        return source === path || source === 'npm:' + name ||
            source.startsWith('npm:' + name + '@');
    });
    if (index === -1) {
        packages.push(path);
    } else {
        const entry = packages[index];
        packages[index] = typeof entry === 'string' ? path : { ...entry, source: path };
    }
}

write('settings.json', {
    defaultProvider: 'openai',
    defaultModel: 'gpt-6.2-sol',
    defaultThinkingLevel: 'low',
    ...(user === 'user' ? { defaultProjectTrust: 'always' } : {}),
    ...settings,
    packages,
});

write('web-search.json', {
    provider: 'openai',
    toolActivation: 'eager',
    ...read('web-search.json'),
});
JS
done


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
