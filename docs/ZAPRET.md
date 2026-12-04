# Zapret2 (DPI Bypass) Operational Runbook

## Purpose

DPI bypass configuration using Zapret2 (`nfqws2` with Lua-based packet mangling engine) via `modules/services/zapret2.nix` wrapping the upstream NixOS `services.zapret2` module.
Designed for zero-rebuild live updates: all domain lists and desync strategies are managed in `dotfiles/zapret/` and can be reloaded or restarted without `nixos-rebuild switch`.

## Ownership

Active. Owned by zerg. Consumed by `profiles/mixins/vpn-suite.nix` via `services.custom-zapret.enable`.

## Local Contracts

- **Core binary**: `pkgs.zapret2` (`nfqws2`).
- **Engine**: Lua modules `zapret-lib.lua` and `zapret-antidpi.lua` symlinked to `/var/lib/zapret2/lua/`.
- **Systemd Service**: `nfqws2@default.service` running as a hardened system service (`User=root`, `ProtectHome=read-only`, `StateDirectoryMode=0755`). `CapabilityBoundingSet`: `CAP_NET_ADMIN`, `CAP_NET_RAW` (DPI/NFQUEUE) plus `CAP_DAC_OVERRIDE`, `CAP_FOWNER`, `CAP_CHOWN` (state-directory maintenance). Details: [SECURITY.md](../SECURITY.md).
- **Firewall Integration**: Native `networking.nftables` (`table inet zapret2`), queue `200`, fwmark `0x40000000`. Only the first 16 packets per connection are forwarded to NFQUEUE (`maxPackets = 16`). Local RFC 1918 and link-local/CGNAT networks are automatically bypassed in nftables.
- **Live Configuration Source**:
  - Main config: [dotfiles/zapret/zapret2.conf](../dotfiles/zapret/zapret2.conf)
  - Domain lists & IPSets: [dotfiles/zapret/lists/](../dotfiles/zapret/lists/)
  - Synced to `/var/lib/zapret2/` in `preStart` with automatic `#` comment stripping, syntax validation, and fallback to the Nix store copy of `dotfiles/zapret/zapret2.conf` if the repo path is absent (`ExecStart` overrides upstream `services.zapret2.profiles` with `@/var/lib/zapret2/zapret2.conf`).
  - Automatic fallback: if `zapret2.conf` has invalid syntax, `preStart` preserves and reverts to `zapret2.conf.last-good` to prevent daemon downtime.
- **Profiles** (in priority order, active configuration in [dotfiles/zapret/zapret2.conf](../dotfiles/zapret/zapret2.conf)):
  1. `http`: TCP port 80, `http_req`, `--lua-desync=http_methodeol`, `--hostlist-auto=/var/lib/zapret2/http-hosts.txt`.
  2. `https-nofake`: TCP ports `443,8443,2053,2083,2087,2096,11700-11702` with pure `--lua-desync=multisplit:pos=1,midsld` (no fake packets) for servers that drop connections on fake TLS packets (AWS CloudFront, Atoma Cloud, Darktide, KF3/PROS/Hydra/EOS from `list-nofake.txt`; ports `11700–11702` are routed to NFQUEUE by `services.custom-zapret.tcpPorts`).
  3. `https-critical`: TCP ports `443,8443,2053,2083,2087,2096` with `--lua-desync=fake:blob=fake_default_tls:tcp_ts=-1000:repeats=1` and `fakedsplit` for YouTube, Discord, and general services (`list-general.txt`, `list-google.txt`, `private-include.txt`).
  4. `https-general`: TCP ports `443,8443,2053,2083,2087,2096` with automatic block detection (`--hostlist-auto=/var/lib/zapret2/https-general-hosts.txt`).
  5. `discord-voice`: UDP ports `19294-19344,50000-65535` with `--filter-l7=discord,stun` and payload detection for `stun,discord_ip_discovery` (`fake` desync packets), leaving non-Discord/non-STUN UDP traffic on those ports free to fall through to `game-udp`.
  6. `quic`: UDP port 443 with fake QUIC initial desync (`list-google.txt`, without `--hostlist-exclude`).
  7. `game-udp`: UDP ports `1024-65535` with `--filter-l7=unknown`, `--out-range=-n4`, `--payload=unknown`, `--ipset=/var/lib/zapret2/lists/ipset-all.txt.gz`, `--ipset-exclude=/var/lib/zapret2/lists/ipset-exclude.txt`, and `--lua-desync=fake:blob=fake_default_quic:repeats=10:payload=unknown` for blocked cloud/game UDP endpoints (AWS GameLift, Cloudflare, Azure, Hetzner, OVH — e.g. Killing Floor 3 / UE5 / Hydra).
- **Hostlists, IPSets & State**:
  - Auto-detected hosts persist under `/var/lib/zapret2/` (`http-hosts.txt`, `https-general-hosts.txt`). `preStart` sets `/var/lib/zapret2`, `/var/lib/zapret2/lists`, `/var/lib/zapret2/lua` to `0777` (`/var/lib/zapret2/fake` stays `0755`), `*-hosts.txt` to `0666`, and `lists/*` + `zapret2.conf` to `0644` so user CLI tools work without `sudo`; see [SECURITY.md](../SECURITY.md) for the trade-off.
  - Private lists (`dotfiles/zapret/lists/private-*.txt` in `.gitignore`, `~/.config/zapret2/private-*.txt`) and decrypted SOPS secrets (`/run/secrets/zapret_private_hosts`, `/run/secrets/zapret_private_exclude`, if declared in `sops.secrets`) are merged in `preStart`.
  - Excluded domains explicitly listed in [dotfiles/zapret/lists/list-exclude.txt](../dotfiles/zapret/lists/list-exclude.txt) and `private-exclude.txt` bypass HTTP/HTTPS DPI desync.
  - Game UDP traffic outside `ipset-all.txt.gz` (or matched by `ipset-exclude.txt`, or recognized as STUN/Discord/QUIC/DTLS/WireGuard/etc.) is untouched by `game-udp`.

## Work Guidance

### Управление на лету (без пересборки системы)

Для работы с Zapret2 в систему установлены пользовательские консольные утилиты (запускаются от обычного пользователя; при необходимости управления службой они запросят `sudo`).

> [!WARNING]
> `zapret-test`, `zapret-start` и `zapret-restart` читают конфиг по **жёстко заданному пути** `/home/zerg/nixos-conf/dotfiles/zapret/zapret2.conf` без fallback'а в Nix store (`ExecReload` также копирует списки из `/home/zerg/nixos-conf/dotfiles/zapret/lists/`). Если репозиторий лежит в другом месте, эти команды не работают: `preStart` подхватит конфиг из store, но `zapret-test` упадёт, а `zapret-start`/`zapret-restart` откажутся запускать сервис. Также `zapret-test` ожидает, что `/var/lib/zapret2/lua` и списки уже созданы первым запуском `nfqws2@default`.
> Кроме того, при активном Happ VPN (`happ-xray`) таймер `happ-zapret-sync.timer` останавливает `nfqws2@default` каждые 5 секунд (а при выключенном Happ — снова запускает его).

```bash
# 1. Быстро перезагрузить списки без разрыва соединений (посылает SIGHUP, требует активного демона):
zapret-reload

# 2. Проверить конфиг, синхронизировать lists/, перезапустить nftables и службу:
zapret-restart

# 3. Полностью остановить службу и снять правила перехвата nftables:
# (если Happ отключён, предварительно остановите happ-zapret-sync.timer — см. Troubleshooting #1)
zapret-stop

# 4. Синхронизировать lists/, восстановить правила nftables и запустить службу:
zapret-start

# 5. Проверить синтаксис dotfiles/zapret/zapret2.conf против текущего /var/lib/zapret2/lists/:
zapret-test

# 6. Проверить статус службы и последние логи:
zapret-status
```

*Прямые вызовы `systemctl` (отличаются от обёрток выше):*
* `sudo systemctl reload nfqws2@default` — копирует `dotfiles/zapret/lists/*` и шлёт `SIGHUP`, но **не** объединяет `~/.config/zapret2/private-*.txt` и `/run/secrets/zapret_private_*` (в отличие от `zapret-restart`/`preStart`).
* `sudo systemctl restart nfqws2@default` — запускает `preStart` (с fallback на `last-good` при ошибке в конфиге), но **не** перезапускает `nftables` (таблицу `inet zapret2` после `zapret-stop` не восстановит).

### Редактирование списков доменов и IPSet

Все файлы списков находятся в [dotfiles/zapret/lists/](../dotfiles/zapret/lists/):
* **[list-nofake.txt](../dotfiles/zapret/lists/list-nofake.txt)**: домены, которые сбрасывают сессию при получении фейковых пакетов (`fatsharkgames.se`, `atoma.cloud`, `amazonaws.com`, `cloudfront.net`, `prismray.io`, `hydragameservices.io`, `epicgames.dev`, `epicgames.com`, `unrealengine.com`, облачные игровые домены). Для них используется чистый `multisplit`.
* **[list-general.txt](../dotfiles/zapret/lists/list-general.txt)**: основные заблокированные ресурсы (Discord, расширения, сторонние сервисы), для которых требуется `fake`.
* **[list-google.txt](../dotfiles/zapret/lists/list-google.txt)**: YouTube и домены сервисов Google.
* **[list-exclude.txt](../dotfiles/zapret/lists/list-exclude.txt)**: исключения (.ru, банки, госуслуги, VK).
* **[ipset-all.txt.gz](../dotfiles/zapret/lists/ipset-all.txt.gz)**: сжатая база CIDR-подсетей облачных и игровых серверов (AWS, Cloudflare, Azure, Hetzner, OVH и др. из `Flowseal/zapret-discord-youtube`), используемая профилем `game-udp`.
* **[ipset-exclude.txt](../dotfiles/zapret/lists/ipset-exclude.txt)**: локальные, multicast и link-local CIDR-исключения для `game-udp`.

Обновление `ipset-all.txt.gz` из апстрима Flowseal (скачивает по HTTPS с `raw.githubusercontent.com`, валидирует CIDR-диапазоны, сжимает в `.gz` и при наличии прав сразу копирует в `/var/lib/zapret2/lists/`):
```bash
cd /home/zerg/nixos-conf
./scripts/zapret-tool update-ipset
zapret-reload   # или zapret-restart, если демон остановлен / при использовании SOPS-списков
```
*(Для работы `update-ipset` требуются доступ к `raw.githubusercontent.com`, `curl` и `gzip` в `PATH`; при наличии `python3` дополнительно выполняется строгая проверка каждого CIDR через `ipaddress`. Другие команды `./scripts/zapret-tool`: `show`, `promote`, `backup-sops`, `add-private`, `exclude-sops`.)*

> [!IMPORTANT]
> **Синтаксис доменных списков**: Указывайте только доменные имена (суффиксы) без протокола (`https://`) и без подстановочных символов (`*`).
> - Правильно: `discord.com`, `googlevideo.com`, `fatsharkgames.se`
> - Неправильно: `https://discord.com`, `*.discord.com`, `discord.com/`
> Zapret2 выполняет поддоменный матчинг автоматически (запись `atoma.cloud` покрывает `bsp-auth-prod.atoma.cloud`). Для `ipset-exclude.txt` используется формат по одной подсети CIDR на строку.

*После добавления или удаления домена достаточно выполнить:*
```bash
zapret-reload
```

### Редактирование стратегий и параметров

Файл [dotfiles/zapret/zapret2.conf](../dotfiles/zapret/zapret2.conf) содержит все флаги, очереди, профили и LUA-десинхронизаторы:
1. Отредактируйте нужный профиль (например, измените стратегию `multisplit` на `split2` или скорректируйте `pos=...`).
2. Проверьте синтаксис:
   ```bash
   zapret-test
   ```
3. Примените изменения:
   ```bash
   zapret-restart
   ```

> [!NOTE]
> В `services.custom-zapret.tcpPorts` уже включены порты `80, 443, 8443, 2053, 2083, 2087, 2096, 11700, 11701, 11702` (включая Kestrel/PROS-порты `11700–11702` для `global-eds.prismray.io`). Чтобы добавить новый **TCP**-порт, нужно **одновременно**:
> 1. Добавить порт в `services.custom-zapret.tcpPorts` в [modules/services/zapret2.nix](../modules/services/zapret2.nix) и пересобрать систему (`sudo nixos-rebuild switch --flake /home/zerg/nixos-conf#zerg`).
> 2. Добавить этот же порт в `--filter-tcp=...` нужного профиля в [dotfiles/zapret/zapret2.conf](../dotfiles/zapret/zapret2.conf) и выполнить `zapret-restart`.
>
> **UDP**-порты опцией `tcpPorts` изменить нельзя: в модуле жёстко задано `services.zapret2.firewall.udpPorts = null` (в nftables перехватываются первые 16 пакетов любых нелокальных UDP-потоков, а фильтрация по портам и L7-протоколам задаётся профилями `discord-voice`, `quic` и `game-udp`).


### Приватные и локальные списки (не попадают в Git)

- **Локальные файлы в репозитории (в `.gitignore`)**: добавьте домены в `dotfiles/zapret/lists/private-exclude.txt` (вручную или через `cd /home/zerg/nixos-conf && ./scripts/zapret-tool add-private <домен>`) или в `dotfiles/zapret/lists/private-include.txt`, затем примените через `zapret-reload` (или `zapret-restart`, если используете файлы из `~/.config/zapret2/` или SOPS).
- **Вне репозитория**: `~/.config/zapret2/private-include.txt` и `~/.config/zapret2/private-exclude.txt` (подхватываются при `zapret-restart` через `preStart`, при `zapret-reload` перезаписываются файлами из `dotfiles/zapret/lists/`).
- **Секреты SOPS (`zapret_private_hosts`, `zapret_private_exclude`)**:
  - Хелперы `cd /home/zerg/nixos-conf && ./scripts/zapret-tool backup-sops` / `exclude-sops <домен>` требуют окружения `nix develop` и ключа `SOPS_AGE_SSH_KEY_PATHS=~/.ssh/id_ed25519` (подробнее — [SOPS.md](SOPS.md)).
  - Чтобы `/run/secrets/zapret_private_*` реально создавались, одного добавления ключа в `secrets.yaml` недостаточно: секрет нужно объявить в `sops.secrets` (в NixOS-конфигурации), выполнить `sudo nixos-rebuild switch --flake /home/zerg/nixos-conf#zerg`, затем `zapret-restart`.
  - Важно: `private-exclude.txt` и `zapret_private_exclude` передаются в `--hostlist-exclude=` (фильтрация по домену/SNI, а не по IP). Чтобы исключить IP-адрес или подсеть из `game-udp`, добавляйте CIDR в [dotfiles/zapret/lists/ipset-exclude.txt](../dotfiles/zapret/lists/ipset-exclude.txt).

### Сосуществование с VPN (Happ)

Zapret привязан к физическим интерфейсам (`enp6s0`, `wlp5s0`) в [hosts/zerg/default.nix](../hosts/zerg/default.nix), чтобы не трогать трафик виртуальных туннелей (`happ-xray`, `tun*`, `awg*`, `warp*`):
```nix
services.custom-zapret.interfaces = [ "enp6s0" "wlp5s0" ];
```

**Однако при включённом Happ Zapret автоматически останавливается.** Причина: демон `nfqws2` ставит в NFQUEUE весь TCP/443, выходящий через `enp6s0`, а профиль `https-general` не имеет hostlist и применяет fake-TLS desync к *любому* TLS-хэндшейку. Это ломает собственные upstream/DoH-соединения xray (`1.1.1.1:443` / `8.8.8.8:443` из `~/.config/Happ/routing.json`): туннель поднимается, но интернет в нём висит.

Переключением управляют две единицы:
- `happ-network.service` (udev на `add|remove` интерфейса `happ-xray`) при подъёме туннеля закрепляет DNS на физическом линке, добавляет policy-route для uid `nobody` (upstream xray идёт напрямую) и останавливает `nfqws2@default`;
- `happ-zapret-sync.timer` каждые 5 секунд сверяет состояние: есть `happ-xray` — демон остановлен, нет — запущен. Таймер нужен потому, что udev-событие `remove` для TUN при отключении из GUI часто не приходит, и без него Zapret оставался бы выключенным навсегда.

Nftables-таблицу `inet zapret2` удалять не нужно: в правиле стоит `queue ... bypass`, поэтому без демона пакеты проходят нетронутыми.

> [!NOTE]
> Пока Happ включён, DPI-обход для `Direct`-доменов не работает. Проверено, что `discord.com` в этом режиме отвечает 200, поэтому менять настройки обычно не требуется. Если же direct-трафик начнёт виснуть — убери discord-домены из **Direct sites** в настройках маршрутизации Happ (GUI → Routing), чтобы они пошли через прокси.

### Включение и отключение в NixOS

Сервис настраивается декларативно в [modules/services/zapret2.nix](../modules/services/zapret2.nix) и включён по умолчанию в [profiles/mixins/vpn-suite.nix](../profiles/mixins/vpn-suite.nix). Для отключения на конкретном хосте переопределите опцию в [hosts/zerg/default.nix](../hosts/zerg/default.nix):
```nix
# Отключение (перекрывает lib.mkDefault true из profiles/mixins/vpn-suite.nix)
services.custom-zapret.enable = false;
```
> [!NOTE]
> Изменение опций на уровне NixOS требует пересборки системы:
> ```bash
> sudo nixos-rebuild switch --flake /home/zerg/nixos-conf#zerg
> ```

---

## Troubleshooting

### 1. Экстренное отключение без пересборки (Emergency Bypass)
Если соединение зависает или `nfqws2` блокирует нужный трафик, отключить обход можно мгновенно (если Happ VPN выключен, обязательно остановите `happ-zapret-sync.timer`, иначе он перезапустит `nfqws2@default` в течение 5 секунд):
```bash
sudo systemctl stop happ-zapret-sync.timer
zapret-stop
```
*Для обратного включения:*
```bash
zapret-start
sudo systemctl start happ-zapret-sync.timer
```

### 2. Сайт сбрасывает сессию (TCP RST / Cloudflare / Atoma Cloud)
Если ресурс сбрасывает соединение при подключении:
1. Добавьте домен в [dotfiles/zapret/lists/list-nofake.txt](../dotfiles/zapret/lists/list-nofake.txt) (и удалите его из `list-general.txt` или `list-google.txt`, если он там присутствует — для `list-nofake.txt` применится мягкий `multisplit` без фейковых пакетов).
2. Примените изменения:
   ```bash
   zapret-reload
   ```
3. Если ресурс является российским и не должен проходить через обход DPI — добавьте его в [dotfiles/zapret/lists/list-exclude.txt](../dotfiles/zapret/lists/list-exclude.txt) и снова выполните `zapret-reload`.

### 3. Очистка кэша автодетекта (Autodetect Cache Reset)
Если в автоматический список попали ложные блокировки:
```bash
# Просмотреть обнаруженные хосты (http-hosts.txt и https-general-hosts.txt)
cd /home/zerg/nixos-conf
./scripts/zapret-tool show

# Очистить кэш автодетекта и перезагрузить службу
truncate -s 0 /var/lib/zapret2/http-hosts.txt /var/lib/zapret2/https-general-hosts.txt
zapret-reload
```

### 4. Логи в реальном времени и предупреждения fallback
```bash
# Логи службы в реальном времени
sudo journalctl -u nfqws2@default.service -f

# Проверка сообщений об ошибках или откате на last-good за текущую загрузку
sudo journalctl -b -u nfqws2@default.service | grep -E "(WARNING|ERROR|could not load)"
```

---

## Verification

Выполняйте при **выключенном** Happ VPN (интерфейс `happ-xray` не должен существовать, иначе `nfqws2@default` остановлен):
```bash
# 1. Проверить статус демона nfqws2:
zapret-status

# 2. Проверить синтаксис конфигурации dotfiles:
zapret-test

# 3. Проверить последние логи службы:
sudo journalctl -b -u nfqws2@default.service -n 50 --no-pager

# 4. Проверить правила и счетчики nftables (таблица должна существовать и накапливать пакеты):
sudo nft list table inet zapret2

# 5. Проверить HTTPS-доступность по профилям десинхронизации (успешное TLS-рукопожатие + HTTP-ответ,
#    например 200/301/302; для API-эндпоинтов вроде auth.fatsharkgames.se допустимы также 403/404/405):
# Тест профиля https-critical (fake TLS desync для YouTube):
curl --connect-timeout 5 -m 10 -Iv https://www.youtube.com

# Тест профиля https-critical (Discord API / CDN):
curl --connect-timeout 5 -m 10 -Iv https://discord.com

# Тест профиля https-nofake (чистый multisplit без фейков для серверов Darktide/AWS):
curl --connect-timeout 5 -m 10 -Iv https://auth.fatsharkgames.se
```
