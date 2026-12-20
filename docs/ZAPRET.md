# Zapret2 (DPI Bypass) Operational Runbook

## Purpose

DPI bypass configuration using Zapret2 (`nfqws2` with Lua-based packet mangling engine) via [modules/services/zapret2.nix](../modules/services/zapret2.nix) wrapping the upstream NixOS `services.zapret2` module.
Designed for zero-rebuild live updates: all domain lists and desync strategies are managed in `dotfiles/zapret/` and can be reloaded or restarted without `nixos-rebuild switch`.

## Ownership

Active. Owned by zerg. Consumed by [profiles/mixins/vpn-suite.nix](../profiles/mixins/vpn-suite.nix) via `services.custom-zapret.enable`.

## Local Contracts

- **Core binary**: `pkgs.zapret2` (`nfqws2`).
- **Engine**: Lua modules `zapret-lib.lua` and `zapret-antidpi.lua` symlinked to `/var/lib/zapret2/lua/`.
- **Systemd Service**: `nfqws2@default.service` running as a hardened system service (`User=root`, `ProtectHome=read-only`, `StateDirectoryMode=0755`). `CapabilityBoundingSet`: `CAP_NET_ADMIN`, `CAP_NET_RAW` (DPI/NFQUEUE) plus `CAP_DAC_OVERRIDE`, `CAP_FOWNER`, `CAP_CHOWN` (state-directory maintenance). Details: [SECURITY.md](../SECURITY.md).
- **Firewall Integration**: Native `networking.nftables` (`table inet zapret2`), queue `200`, fwmark `0x40000000`. Both `services.custom-zapret.tcpPorts` and `services.zapret2.firewall.udpPorts` default to `null`, so only the first 16 packets per connection (`maxPackets = 16`) of all non-local TCP and UDP flows are forwarded to NFQUEUE; filtering by ports, L7 protocol, hostlists, and IPSets happens inside `nfqws2` profiles. Local RFC 1918 and link-local/CGNAT networks are automatically bypassed in nftables.
- **Live Configuration Source**:
  - Main config: [dotfiles/zapret/zapret2.conf](../dotfiles/zapret/zapret2.conf)
  - Domain lists & IPSets: [dotfiles/zapret/lists/](../dotfiles/zapret/lists/)
  - Synced to `/var/lib/zapret2/` in `preStart` with automatic `#` comment stripping, syntax validation, and fallback to the Nix store copy of `dotfiles/zapret/zapret2.conf` if the repo path is absent (`ExecStart` overrides upstream `services.zapret2.profiles` with `@/var/lib/zapret2/zapret2.conf`).
  - Automatic fallback: when started via `systemd` directly (`systemctl start/restart nfqws2@default`), if `zapret2.conf` has invalid syntax, `preStart` preserves and reverts to `zapret2.conf.last-good` to prevent daemon downtime (note that `zapret-start` and `zapret-restart` abort early on `zapret-test` failure instead of triggering `last-good` fallback).
- **Profiles** (in priority order, active configuration in [dotfiles/zapret/zapret2.conf](../dotfiles/zapret/zapret2.conf)):
  1. `http`: TCP port `80`, `http_req`, `--lua-desync=http_methodeol`, `--hostlist-auto=/var/lib/zapret2/http-hosts.txt`.
  2. `https-nofake`: TCP ports `443,8443,2053,2083,2087,2096,11700-11702` with pure `--lua-desync=multisplit:pos=1,midsld` (no fake packets) for servers that drop connections on fake TLS packets (AWS CloudFront, Atoma Cloud, Darktide, KF3/PROS/Hydra/EOS/EAC/Vivox/PlayFab/Unity from `list-nofake.txt`).
  3. `kestrel-tcp`: TCP ports `11700-11702` with `--filter-l7=unknown`, `--ipset=ipset-all.txt.gz` + `ipset-games.txt`, `--ipset-exclude=ipset-exclude.txt`, `--out-range=-d2`, `--payload=unknown`, and `--lua-desync=multisplit:pos=2:payload=unknown` for non-TLS Kestrel/PROS binary traffic (e.g. `global-eds.prismray.io:11700-11701`).
  4. `https-critical`: TCP ports `443,8443,2053,2083,2087,2096` with `--lua-desync=fake:blob=fake_default_tls:tcp_ts=-1000:repeats=1` and `fakedsplit` for YouTube, Discord, and general services (`list-general.txt`, `list-google.txt`, `private-include.txt`).
  5. `https-general`: TCP ports `443,8443,2053,2083,2087,2096` with automatic block detection (`--hostlist-auto=/var/lib/zapret2/https-general-hosts.txt`).
  6. `game-tcp`: TCP ports `1024-65535` with `--filter-l7=tls`, `--ipset=ipset-all.txt.gz` + `ipset-games.txt`, `--ipset-exclude=ipset-exclude.txt`, `--hostlist-exclude=list-exclude.txt` + `private-exclude.txt`, `--payload=tls_client_hello`, and `--lua-desync=multisplit:pos=1,midsld` for non-443 TLS on game/TURN/UE5 Beacon ports (e.g. `3478`, `5349`, dynamic cloud endpoints), leaving SSH (port 22) and excluded hosts untouched.
  7. `discord-voice`: UDP ports `443,1024-65535` with `--filter-l7=discord,stun`, `--ipset-exclude=ipset-exclude.txt`, `--payload=stun,discord_ip_discovery`, and `--lua-desync=fake:blob=0x00000000000000000000000000000000:repeats=6` (covers Discord Voice IP Discovery as well as STUN/TURN on `443`, `3478`, `5349`, `19302`, and Hydra5/EOS dynamic ports). Non-Discord/non-STUN UDP falls through to `quic` / `game-udp`.
  8. `quic`: UDP port `443` with `--filter-l7=quic`, `--payload=quic_initial`, `list-google.txt` + `list-general.txt`, `--hostlist-exclude=list-exclude.txt` + `private-exclude.txt`, and `--lua-desync=fake:blob=fake_default_quic:repeats=6`.
  9. `game-udp`: UDP ports `1024-65535` with `--filter-l7=dtls,unknown`, `--ipset=ipset-all.txt.gz` + `ipset-games.txt`, `--ipset-exclude=ipset-exclude.txt`, `--out-range=-n2`, `--payload=dtls_client_hello,unknown`, and `--lua-desync=fake:blob=fake_default_quic:repeats=10:payload=dtls_client_hello,unknown` for blocked cloud/game UDP and DTLS endpoints (AWS GameLift, GCP/Edgegap, Azure, Cloudflare, Hetzner, OVH — e.g. Killing Floor 3 / UE5 / Hydra / EOS).
- **Hostlists, IPSets & State**:
  - Auto-detected hosts persist under `/var/lib/zapret2/` (`http-hosts.txt`, `https-general-hosts.txt`). `preStart` sets `/var/lib/zapret2`, `/var/lib/zapret2/lists`, `/var/lib/zapret2/lua` to `0777` (`/var/lib/zapret2/fake` stays `0755`), `*-hosts.txt` to `0666`, and `lists/*` + `zapret2.conf` to `0644` so user CLI tools work without `sudo`; see [SECURITY.md](../SECURITY.md) for the trade-off.
  - Private lists (`dotfiles/zapret/lists/private-*.txt` in `.gitignore`, plus hardcoded `/home/zerg/.config/zapret2/private-include.txt` and `/home/zerg/.config/zapret2/private-exclude.txt`) and decrypted SOPS secrets (`/run/secrets/zapret_private_hosts`, `/run/secrets/zapret_private_exclude`, if declared in `sops.secrets`) are merged in `preStart` (note: `preStart` appends and deduplicates into `/var/lib/zapret2/lists/private-include.txt`, so removing a domain from `private-include.txt` / SOPS requires truncating `/var/lib/zapret2/lists/private-include.txt` before `zapret-restart`).
  - Excluded domains explicitly listed in [dotfiles/zapret/lists/list-exclude.txt](../dotfiles/zapret/lists/list-exclude.txt) and `private-exclude.txt` bypass HTTP/HTTPS/QUIC/`game-tcp` DPI desync.
  - Game UDP/DTLS and high-port game TCP traffic outside `ipset-all.txt.gz` + `ipset-games.txt` (or matched by `ipset-exclude.txt`) is untouched by `game-udp` / `kestrel-tcp` / `game-tcp`.

## Work Guidance

### Управление на лету (без пересборки системы)

Для работы с Zapret2 в систему установлены пользовательские консольные утилиты (запускаются от обычного пользователя; при необходимости управления службой они запросят `sudo`).

> [!WARNING]
> `zapret-test`, `zapret-start` и `zapret-restart` читают конфиг по **жёстко заданному пути** `/home/zerg/nixos-conf/dotfiles/zapret/zapret2.conf` без fallback'а в Nix store (`ExecReload` также копирует списки из `/home/zerg/nixos-conf/dotfiles/zapret/lists/`). Если репозиторий лежит в другом месте, эти команды не работают: `preStart` подхватит конфиг из store, но `zapret-test` упадёт, а `zapret-start`/`zapret-restart` откажутся запускать сервис. Также `zapret-test` (и поэтому `zapret-start` / `zapret-restart`) ожидает, что `/var/lib/zapret2/lua` и списки уже созданы первым запуском `sudo systemctl start nfqws2@default`.
> Кроме того, при активном Happ VPN (`happ-xray`) и настройке по умолчанию `services.happ.pauseZapretWhileConnected = true` таймер `happ-zapret-sync.timer` останавливает `nfqws2@default` каждые 5 секунд (а при выключении Happ — снова запускает его). Пока `nfqws2@default` остановлен, `zapret-reload` завершится ошибкой (`is not active, cannot reload`) и не скопирует списки.
> Тот же режим добавляет юниту условие `ConditionPathExists=!/sys/class/net/happ-xray`: при поднятом туннеле `systemctl start/restart nfqws2@default` (в том числе `zapret-start`) завершается успешно, но **не запускает** демон. Это защищает активацию `nixos-rebuild switch` от гонки с таймером, который иначе убивает только что запущенный сервис и роняет весь switch с `status 4`.

```bash
# 1. Быстро перезагрузить списки без разрыва соединений (посылает SIGHUP, требует активного демона):
zapret-reload

# 2. Проверить конфиг, синхронизировать lists/, перезапустить nftables и службу:
zapret-restart

# 3. Полностью остановить службу и снять правила перехвата nftables:
# (если Happ отключён и pauseZapretWhileConnected = true, предварительно остановите happ-zapret-sync.timer — см. Troubleshooting #1)
zapret-stop

# 4. Синхронизировать lists/, восстановить правила nftables и запустить службу:
zapret-start

# 5. Проверить синтаксис dotfiles/zapret/zapret2.conf против текущего /var/lib/zapret2/lists/:
zapret-test

# 6. Проверить статус службы и последние логи:
zapret-status
```

*Отличия команд друг от друга:*
* `zapret-reload` / `sudo systemctl reload nfqws2@default` — требует уже запущенного `nfqws2@default`, копирует `dotfiles/zapret/lists/*` и шлёт `SIGHUP`, но **не** объединяет `/home/zerg/.config/zapret2/private-*.txt` и `/run/secrets/zapret_private_*`; более того, при наличии `dotfiles/zapret/lists/private-exclude.txt` перезаписывает `/var/lib/zapret2/lists/private-exclude.txt` и затирает записи из `~/.config/zapret2/` и SOPS до следующего `zapret-restart`.
* `zapret-restart` / `zapret-start` — сначала копируют `dotfiles/zapret/lists/*`, затем проверяют `zapret-test` (при ошибке завершаются с кодом 1 без рестарта демона и без отката на `last-good`), после чего вызывают `preStart` и пересоздают `nftables`.
* `sudo systemctl restart nfqws2@default` — запускает `preStart` (с откатом на `last-good` при ошибке в конфиге), но **не** перезапускает `nftables` (таблицу `inet zapret2` после `zapret-stop` не восстановит).

### Редактирование списков доменов и IPSet

Все файлы списков находятся в [dotfiles/zapret/lists/](../dotfiles/zapret/lists/):
* **[list-nofake.txt](../dotfiles/zapret/lists/list-nofake.txt)**: домены, которые сбрасывают сессию при получении фейковых пакетов (`fatsharkgames.se`, `atoma.cloud`, `amazonaws.com`, `cloudfront.net`, `prismray.io`, `hydragameservices.io`, `epicgames.dev`, `epicgames.com`, `epicgames.net`, `on.epicgames.com`, `easyanticheat.net`, `eac-cdn.com`, `playfab.com`, `playfabapi.com`, `unity3d.com`, `vivox.com`, `tripwireinteractive.net`, `tripwireinteractive.com`, облачные игровые домены). Для них используется чистый `multisplit`.
* **[list-general.txt](../dotfiles/zapret/lists/list-general.txt)**: основные заблокированные ресурсы (Discord, расширения, сторонние сервисы), для которых требуется `fake`.
* **[list-google.txt](../dotfiles/zapret/lists/list-google.txt)**: YouTube и домены сервисов Google.
* **[list-exclude.txt](../dotfiles/zapret/lists/list-exclude.txt)**: исключения (конкретные `.ru`-домены, банки, госуслуги, VK, а также отдельные не-`.ru` исключения вроде `github.com`, `twitch.tv`, `steamcommunity.com`; общего правила на всю зону `.ru` в `zapret2.conf` нет — незанесённые `.ru`-домены попадают в `https-general`).
* **[ipset-all.txt.gz](../dotfiles/zapret/lists/ipset-all.txt.gz)**: сжатая база CIDR-подсетей облачных и игровых серверов из `Flowseal/zapret-discord-youtube`, используемая профилями `kestrel-tcp`, `game-tcp` и `game-udp`.
* **[ipset-games.txt](../dotfiles/zapret/lists/ipset-games.txt)**: дополнительные игровые/облачные CIDR (подсети KF3/Hydra/PROS, GCP/Edgegap, полные IPv4-блоки Cloudflare, AWS EU/GameLift и Azure EU). Хранится отдельно, чтобы `./scripts/zapret-tool update-ipset` не затирал его при обновлении `ipset-all.txt.gz`.
* **[ipset-exclude.txt](../dotfiles/zapret/lists/ipset-exclude.txt)**: локальные, multicast и link-local CIDR-исключения для `kestrel-tcp`, `game-tcp`, `discord-voice` и `game-udp`.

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
> Zapret2 выполняет поддоменный матчинг автоматически (запись `atoma.cloud` покрывает `bsp-auth-prod.atoma.cloud`). Для `ipset-games.txt` и `ipset-exclude.txt` используется формат по одной подсети CIDR на строку (строки с `#` игнорируются).

*После добавления или удаления домена (при выключенном Happ или при `pauseZapretWhileConnected = false`; если используете SOPS/`~/.config/zapret2/`, выполняйте `zapret-restart` вместо `zapret-reload`):*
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
> В [modules/services/zapret2.nix](../modules/services/zapret2.nix) и `services.custom-zapret.tcpPorts`, и `services.zapret2.firewall.udpPorts` по умолчанию равны `null`: в nftables перехватываются первые 16 пакетов любых нелокальных TCP- и UDP-потоков, а фильтрация по портам, L7 и IPSet выполняется профилями в [dotfiles/zapret/zapret2.conf](../dotfiles/zapret/zapret2.conf) (поэтому добавлять новые порты в `zapret2.nix` при правке `--filter-tcp=` / `--filter-udp=` обычно не нужно). Если же вы явно задали список портов в `services.custom-zapret.tcpPorts`, новые TCP-порты нужно добавить **одновременно** в [hosts/zerg/default.nix](../hosts/zerg/default.nix) (с `sudo nixos-rebuild switch --flake /home/zerg/nixos-conf#zerg`) и в `zapret2.conf` (с `zapret-restart`).


### Приватные и локальные списки (не попадают в Git)

- **Локальные файлы в репозитории (в `.gitignore`)**: добавьте домены в `dotfiles/zapret/lists/private-exclude.txt` (вручную или через `cd /home/zerg/nixos-conf && ./scripts/zapret-tool add-private <домен>`) или в `dotfiles/zapret/lists/private-include.txt`, затем примените через `zapret-restart` (или `zapret-reload`, если не используете файлы в `~/.config/zapret2/` и SOPS и демон запущен).
- **Вне репозитория**: `/home/zerg/.config/zapret2/private-include.txt` и `/home/zerg/.config/zapret2/private-exclude.txt` (подхватываются при `zapret-restart` через `preStart`; при `zapret-reload` файл `private-exclude.txt` перезаписывается из `dotfiles/zapret/lists/`, а удаление строк из `private-include.txt` требует очистки `/var/lib/zapret2/lists/private-include.txt` перед `zapret-restart`).
- **Секреты SOPS (`zapret_private_hosts`, `zapret_private_exclude`)**:
  - Хелперы `./scripts/zapret-tool backup-sops` / `exclude-sops <домен>` требуют окружения `nix develop` и ключа `SOPS_AGE_SSH_KEY_PATHS=~/.ssh/id_ed25519` (подробнее — [SOPS.md](SOPS.md)):
    ```bash
    cd /home/zerg/nixos-conf
    SOPS_AGE_SSH_KEY_PATHS=~/.ssh/id_ed25519 nix develop -c ./scripts/zapret-tool exclude-sops example.com
    ```
  - Чтобы `/run/secrets/zapret_private_*` реально создавались, одного добавления ключа в `secrets.yaml` недостаточно: секрет нужно объявить в `sops.secrets` (в NixOS-конфигурации), выполнить `sudo nixos-rebuild switch --flake /home/zerg/nixos-conf#zerg`, затем `zapret-restart`.
  - Важно: `private-exclude.txt` и `zapret_private_exclude` передаются в `--hostlist-exclude=` (фильтрация по домену/SNI, а не по IP). Чтобы исключить IP-адрес или подсеть из `kestrel-tcp`/`game-tcp`/`discord-voice`/`game-udp`, добавляйте CIDR в [dotfiles/zapret/lists/ipset-exclude.txt](../dotfiles/zapret/lists/ipset-exclude.txt) (у профилей `http`, `https-nofake`, `https-critical`, `https-general` и `quic` опция `--ipset-exclude` в `zapret2.conf` не задана).

### Сосуществование с VPN (Happ)

Zapret привязан к физическим интерфейсам (`enp6s0`, `wlp5s0`) в [hosts/zerg/default.nix](../hosts/zerg/default.nix), чтобы не трогать трафик виртуальных туннелей (`happ-xray`, `tun*`, `awg*`, `warp*`):
```nix
services.custom-zapret.interfaces = [ "enp6s0" "wlp5s0" ];
```

В конфигурации по умолчанию (`services.happ.pauseZapretWhileConnected = true`) действует режим **автопереключения**: при включённом Happ весь трафик идёт через VPN, а `nfqws2@default` автоматически останавливается; при выключении Happ — запускается обратно. Причина: профиль `https-general` не имеет hostlist и применяет fake-TLS desync к *любому* TLS-хэндшейку на физическом линке, что без явных исключений ломает upstream/DoH-соединения `xray`.

Политикой управляют две единицы в [modules/happ/happ-module.nix](../modules/happ/happ-module.nix):
- `happ-network.service` (udev на `add|remove` интерфейса `happ-xray`) при подъёме туннеля закрепляет DNS на `services.happ.physicalInterface` (по умолчанию `enp6s0`; при переходе на Wi-Fi задайте `services.happ.physicalInterface = "wlp5s0";` в [hosts/zerg/default.nix](../hosts/zerg/default.nix) и пересоберите систему): выставляет `Domains=~.`, `DefaultRoute=yes` на `physicalInterface` и `DefaultRoute=no` на `happ-xray` (исключает split-brain DNS между линками), добавляет policy-route в таблицу `1010` для uid `65534` (`nobody` — upstream `xray` идёт напрямую), удаляет IPv6-маршрут по умолчанию с `happ-xray` (туннель отбрасывает IPv6 UDP и ломает STUN/DTLS/Discord voice) и при `pauseZapretWhileConnected = true` останавливает `nfqws2@default`.
- `happ-zapret-sync.timer` каждые 5 секунд сверяет состояние: при наличии `happ-xray` гарантирует удаление отложенно добавленного IPv6 default-маршрута на туннеле и (если `pauseZapretWhileConnected = true`) синхронизирует остановку/запуск `nfqws2@default` (udev-событие `remove` для TUN при отключении из GUI часто не приходит).

Дополнительно в [modules/networking/base.nix](../modules/networking/base.nix) для `systemd-resolved` задано `DNSSEC = "allow-downgrade"`, чтобы поддомены игровых сервисов и CDN с проблемными DNSSEC-делегациями не возвращали `SERVFAIL`.

Nftables-таблицу `inet zapret2` удалять при остановке демона не нужно: в правилах стоит `queue ... bypass`, поэтому без `nfqws2` пакеты проходят нетронутыми.

> [!NOTE]
> Некоторые выходные узлы Happ (например, отдельные серверы в Турции) могут резать **UDP/443** (QUIC / STUN на порту 443), а также блокироваться игровыми серверами. Если в режиме VPN игра или голос Discord нестабильны на текущем сервере — переключите локацию в Happ на европейский узел (DE/NL/FI/PL), который пропускает UDP/443 и даёт меньший пинг до EU-серверов.

#### Переключение на раздельное туннелирование (Direct в Happ + одновременный Zapret2)

Если в будущем потребуется, чтобы домены/подсети из списка `Direct` в Happ выходили напрямую через `enp6s0` **одновременно** с работающим Zapret2:
1. **Исключите VPN-серверы и апстрим Happ из Zapret2**, иначе `https-general` и `game-udp` сломают сам туннель:
   - добавьте домен вашего VPN-провайдера (в локальном `dotfiles/zapret/lists/private-exclude.txt` уже прописан `externcashpn.cv`; для дополнительных доменов используйте `cd /home/zerg/nixos-conf && ./scripts/zapret-tool add-private <домен>`);
   - добавьте IP/CIDR ваших VPN-серверов в [dotfiles/zapret/lists/ipset-exclude.txt](../dotfiles/zapret/lists/ipset-exclude.txt) — это защитит от `kestrel-tcp`, `game-tcp`, `discord-voice` и `game-udp` (учтите, что в профилях `http`, `https-nofake`, `https-critical`, `https-general` на TCP 443 и `quic` на UDP 443 `--ipset-exclude` не включён, поэтому для upstream-соединений на 443 должен использоваться домен/SNI из `private-exclude.txt`, либо нужно добавить `--ipset-exclude` в `https-general` / `quic` в `zapret2.conf`).
2. **Отключите автопаузу Zapret2** в [hosts/zerg/default.nix](../hosts/zerg/default.nix):
   ```nix
   services.happ.pauseZapretWhileConnected = false;
   ```
3. **Примените систему и перезапустите Zapret2**:
   ```bash
   sudo nixos-rebuild switch --flake /home/zerg/nixos-conf#zerg
   zapret-restart
   ```
4. **Настройте Direct-правила в Happ** (GUI → Routing или `~/.config/Happ/routing.json`): включите активный профиль маршрутизации и внесите нужные игровые/голосовые домены и подсети в `directSites` / `directIp`.
5. **Откат назад** к автопереключению: удалите строку `services.happ.pauseZapretWhileConnected = false;` (или замените на `true`) в [hosts/zerg/default.nix](../hosts/zerg/default.nix) и снова выполните `sudo nixos-rebuild switch --flake /home/zerg/nixos-conf#zerg`.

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
Если соединение зависает или `nfqws2` блокирует нужный трафик, отключить обход можно мгновенно (если `pauseZapretWhileConnected = true`, обязательно остановите `happ-zapret-sync.timer`, иначе при отключённом Happ он перезапустит `nfqws2@default` в течение 5 секунд):
```bash
sudo systemctl stop happ-zapret-sync.timer
zapret-stop
```
*Для обратного включения:*
```bash
zapret-start
sudo systemctl start happ-zapret-sync.timer
```
*(Если Happ VPN при этом подключён и `pauseZapretWhileConnected = true`, `happ-zapret-sync.timer` снова остановит `nfqws2@default` в течение 5 секунд — это ожидаемо.)*

### 2. Сайт сбрасывает сессию (TCP RST / Cloudflare / Atoma Cloud / EOS / PROS)
Если ресурс сбрасывает соединение при подключении:
1. Добавьте домен в [dotfiles/zapret/lists/list-nofake.txt](../dotfiles/zapret/lists/list-nofake.txt) (и удалите его из `list-general.txt` или `list-google.txt`, если он там присутствует — для `list-nofake.txt` применится мягкий `multisplit` без фейковых пакетов).
2. Примените изменения (при работающем `nfqws2@default` — через `zapret-reload`; при остановленном или при использовании SOPS/`~/.config/zapret2/` — через `zapret-restart`):
   ```bash
   zapret-reload
   ```
3. Если ресурс является российским (или это домен вашего VPN) и не должен проходить через обход DPI — добавьте его в [dotfiles/zapret/lists/list-exclude.txt](../dotfiles/zapret/lists/list-exclude.txt) или `private-exclude.txt` и снова примените изменения (`zapret-reload` или `zapret-restart`).

### 3. Очистка кэша автодетекта (Autodetect Cache Reset)
Если в автоматический список попали ложные блокировки (например, домены VPN-серверов):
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

### Режим Zapret2 (Happ VPN выключен)

Убедитесь, что интерфейс `happ-xray` отсутствует (`ip link show happ-xray` возвращает ошибку `Device "happ-xray" does not exist`; при `pauseZapretWhileConnected = true` активный `happ-xray` останавливает `nfqws2@default`):
```bash
# 1. Проверить статус демона nfqws2:
zapret-status

# 2. Проверить синтаксис конфигурации dotfiles (должно быть 9 профилей и ipset-games.txt):
zapret-test

# 3. Проверить последние логи службы:
sudo journalctl -b -u nfqws2@default.service -n 50 --no-pager

# 4. Проверить правила и счетчики nftables (таблица должна существовать и накапливать пакеты для TCP и UDP):
sudo nft list table inet zapret2

# 5. Проверить HTTPS-доступность по профилям десинхронизации:
# Тест профиля https-critical (YouTube):
curl --connect-timeout 5 -m 10 -Iv https://www.youtube.com

# Тест профиля https-critical (Discord API):
curl --connect-timeout 5 -m 10 -Iv https://discord.com/api/v10/gateway

# Тест профиля https-nofake (чистый multisplit без фейков для Darktide / KF3 PROS / EOS):
curl --connect-timeout 5 -m 10 -Iv https://auth.fatsharkgames.se
curl --connect-timeout 5 -m 10 -Iv https://global-eds.prismray.io:11702
```

### Режим Happ VPN (`happ-xray` включён)

```bash
# 1. Убедиться, что на happ-xray нет IPv6 default-маршрута, а DNS закреплён на enp6s0:
ip -6 route show
resolvectl status

# 2. Проверить службы Happ (`happ-network` имеет `Type=oneshot` и в норме показывает `inactive (dead)`, поэтому её историю смотрим через `journalctl`):
systemctl status happd happ-zapret-sync.timer --no-pager
journalctl -u happ-network -n 10 --no-pager

# 3. Проверить Discord API/WSS и PROS/EOS через VPN:
curl --connect-timeout 5 -m 10 -Iv https://discord.com/api/v10/gateway
curl --connect-timeout 5 -m 10 -Iv https://global-eds.prismray.io:11702
```
