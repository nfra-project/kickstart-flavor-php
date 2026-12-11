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

# Install PI Coding Agent
npm install -g @earendil-works/pi-coding-agent
# Install Tools for pi
sudo apt install -y ripgrep fd-find

npm install -g --prefix /usr --legacy-peer-deps \
    pi-smart-fetch \
    @apmantza/greedysearch-pi \
    pi-web-access \
    @juicesharp/rpiv-ask-user-question
##cp /root/flavor/000-default.conf /etc/apache2/sites-available/

## Set default model and trust
sudo -u user -H sh -c '
  set -e
  mkdir -p "$HOME/.pi/agent"

  printf "%s\n" \
    "{" \
    "  \"defaultProvider\": \"openai\"," \
    "  \"defaultModel\": \"gpt-6.2-sol\"," \
    "  \"defaultThinkingLevel\": \"low\"," \
    "  \"defaultProjectTrust\": \"always\"," \
    "  \"packages\": [" \
    "    \"/usr/lib/node_modules/pi-smart-fetch\"," \
    "    \"/usr/lib/node_modules/@apmantza/greedysearch-pi\"," \
    "    \"/usr/lib/node_modules/pi-web-access\"," \
    "    \"/usr/lib/node_modules/@juicesharp/rpiv-ask-user-question\"" \
    "  ]" \
    "}" > "$HOME/.pi/agent/settings.json"

  printf "%s\n" \
    "{" \
    "  \"provider\": \"openai\"," \
    "  \"toolActivation\": \"eager\"" \
    "}" > "$HOME/.pi/agent/web-search.json"
'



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
