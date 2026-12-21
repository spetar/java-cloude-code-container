# java-cloude-code-container

Docker image za razvoj v Javi s Claude Code. Claude teče kot navaden
uporabnik in sme izvajati samo ukaze za Javo in Maven ter vgrajene bralne
ukaze. Mapa `.git` je na voljo samo za branje.

## Vsebina imagea

| Komponenta | Namen |
|---|---|
| Debian slim | osnovni sistem |
| Claude Code | CLI |
| Amazon Corretto 25 | JDK |
| Maven 3 | gradnja, testi, odvisnosti |
| git | pregled sprememb (samo branje) |

## Zahteve

- Linux ali WSL 2 z delujočim Dockerjem
- račun z dostopom do Claude Code
- projekt, ki je repozitorij git

## Datoteke

Ustvari mapo, ločeno od projektov, in vanjo shrani obe datoteki:

```
java-cloude-code-container/
├── Dockerfile
├── managed-settings.json
└── README.md
```

### Dockerfile

```dockerfile
# 1. faza: prenos Claude Code
FROM debian:stable-slim AS claude
ARG CLAUDE_VERSION=stable
RUN apt-get update \
 && apt-get install -y --no-install-recommends curl ca-certificates
WORKDIR /tmp
RUN curl -fsSL https://claude.ai/install.sh | bash -s -- ${CLAUDE_VERSION} \
 && cp -L /root/.local/bin/claude /usr/local/bin/claude

# 2. faza: JDK
FROM amazoncorretto:25 AS jdk
RUN cp -RL /usr/lib/jvm/java-25-amazon-corretto /opt/corretto

# 3. faza: Maven
FROM maven:3-eclipse-temurin-25-noble AS maven

# Končni image
FROM debian:stable-slim
ARG UID=1000

RUN apt-get update \
 && apt-get install -y --no-install-recommends git \
 && rm -rf /var/lib/apt/lists/*

COPY --from=claude /usr/local/bin/claude /usr/local/bin/claude
COPY --from=claude /etc/ssl/certs/ca-certificates.crt /etc/ssl/certs/ca-certificates.crt
COPY --from=jdk /opt/corretto /opt/java/openjdk
COPY --from=maven /usr/share/maven /usr/share/maven
COPY managed-settings.json /etc/claude-code/managed-settings.json

RUN chmod 755 /etc/claude-code \
 && chmod 644 /etc/claude-code/managed-settings.json \
 && ln -s /opt/java/openjdk/bin/* /usr/local/bin/ \
 && ln -s /usr/share/maven/bin/mvn /usr/local/bin/mvn \
 && useradd -m -u ${UID} -s /bin/bash dev \
 && mkdir -p /home/dev/.claude /home/dev/.m2 /workspace \
 && chown dev:dev /home/dev/.claude /home/dev/.m2 /workspace

ENV JAVA_HOME=/opt/java/openjdk \
    SHELL=/bin/bash \
    CLAUDE_CONFIG_DIR=/home/dev/.claude \
    DISABLE_UPDATES=1

USER dev
WORKDIR /workspace

# Gradnja se ustavi, če katera od komponent ne deluje
RUN java -version && mvn -version && git --version && claude --version \
 && keytool -list -cacerts -storepass changeit > /dev/null \
 && test -r /etc/claude-code/managed-settings.json

ENTRYPOINT ["claude"]
```

### managed-settings.json

```json
{
  "allowManagedPermissionRulesOnly": true,
  "permissions": {
    "defaultMode": "dontAsk",
    "disableBypassPermissionsMode": "disable",
    "disableAutoMode": "disable",
    "allow": [
      "Bash(java *)",
      "Bash(javac *)",
      "Bash(jar *)",
      "Bash(jps *)",
      "Bash(mvn *)",
      "Edit(*)",
      "Write(*)"
    ],
    "deny": ["WebFetch", "WebSearch", "mcp__*"]
  }
}
```

## Razlaga Dockerfile

- **Več faz:** `curl` in druga orodja za namestitev ostanejo v začetnih
  fazah. V končni image se kopirajo samo potrebne datoteke.
- **Faza `claude`:** namesti različico iz `CLAUDE_VERSION`. `cp -L` kopira
  dejanski program namesto simbolne povezave.
- **Faza `jdk`:** `cp -RL` povezave nadomesti z datotekami, da po kopiranju
  ne kažejo v prazno.
- **Faza `maven`:** iz nje se vzame samo Maven, ne pa Java.
- **`ca-certificates.crt`:** korenska potrdila za povezave HTTPS.
- **`ARG UID`:** uporabnik `dev` dobi isti UID kot uporabnik na gostitelju,
  zato imajo datoteke v projektu pravega lastnika.
- **`CLAUDE_CONFIG_DIR`:** prijava in nastavitve so v eni mapi, ki se shrani
  v volumen.
- **`DISABLE_UPDATES`:** Claude Code se posodobi samo z novo gradnjo.
- **`USER dev`:** vse od tu naprej teče brez pravic `root`.

## Razlaga nastavitev

| Nastavitev | Učinek |
|---|---|
| `allowManagedPermissionRulesOnly` | projekt ne more dodati svojih dovoljenj |
| `defaultMode: dontAsk` | zavrne vse, kar bi zahtevalo potrditev |
| `disableBypassPermissionsMode` | onemogoči način brez dovoljenj |
| `disableAutoMode` | onemogoči samodejno odobravanje |
| `allow` | dovoljeni ukazi in urejanje datotek v projektu |
| `deny` | izklopi spletna orodja in strežnike MCP |

Datoteka je v lasti `root`, zato je `dev` ne more spremeniti. Po vsaki
spremembi je treba image zgraditi znova.

## Gradnja

V mapi z `Dockerfile`, kot navaden uporabnik (ne `root`):

```bash
docker build --build-arg UID=$(id -u) -t java-cloude-code-container .
```

Za točno določeno različico Claude Code dodaj
`--build-arg CLAUDE_VERSION=<različica>`.

## Zagon

V korenski mapi projekta:

```bash
docker run --rm -it \
  --cap-drop=ALL \
  --security-opt=no-new-privileges \
  -v "$PWD":/workspace \
  --mount type=bind,source="$PWD/.git",target=/workspace/.git,readonly \
  -v claude-config:/home/dev/.claude \
  -v claude-m2:/home/dev/.m2 \
  java-cloude-code-container
```

| Možnost | Namen |
|---|---|
| `--rm` | po izhodu izbriše vsebnik, volumna ostaneta |
| `--cap-drop=ALL` | odvzame posebne pravice jedra |
| `no-new-privileges` | prepreči pridobivanje novih pravic |
| `-v "$PWD":/workspace` | priklopi projekt za branje in pisanje |
| `--mount ... .git ... readonly` | zaščiti zgodovino, nastavitve in hooks |
| `claude-config` | ohrani prijavo in nastavitve |
| `claude-m2` | ohrani odvisnosti Mavena |

### Prva prijava

1. Odpri izpisani URL v brskalniku na gostitelju.
2. Prijavi se in kopiraj kodo.
3. Kodo prilepi v terminal.

## Preverjanje

Orodja in uporabnik (UID ne sme biti 0):

```bash
docker run --rm --entrypoint bash java-cloude-code-container -c \
  'id; java -version; mvn -version; command -v curl python3 node || echo "ni drugih orodij"'
```

Zaščita `.git`, v korenski mapi projekta:

```bash
docker run --rm --entrypoint bash \
  -v "$PWD":/workspace \
  --mount type=bind,source="$PWD/.git",target=/workspace/.git,readonly \
  java-cloude-code-container -c 'touch .git/test; mv .git .git-old; git status --short'
```

`touch` in `mv` morata javiti napako, `git status` pa mora delovati.
Dovoljenja v Claude Code preveriš z ukazom `/permissions`.

## Potek dela

1. Na gostitelju shrani trenutno stanje v commit.
2. Zaženi vsebnik in delaj s Claudom.
3. Na gostitelju preglej `git status` in `git diff`.
4. Commit in push naredi na gostitelju.

## Posodabljanje

```bash
docker build --pull --no-cache --build-arg UID=$(id -u) -t java-cloude-code-container .
```

`--pull` prenese nove osnovne image, `--no-cache` pa znova namesti
Claude Code.

## Varnostne omejitve

- **Java in Maven lahko izvedeta poljubno kodo.** Seznam dovoljenih ukazov
  zato ni varnostna meja. Dejanska meja je vsebnik.
- **Omrežje je odprto.** Koda v vsebniku lahko pošilja podatke ven, tudi
  izvorno kodo in prijavne podatke Claude Code.
- **Projekt je zapisljiv.** Claude lahko spremeni ali izbriše vse razen
  `.git`. Pred gradnjo na gostitelju preglej tudi `pom.xml`, `.mvn/` in
  `mvnw`.
- **Ne priklapljaj** `/var/run/docker.sock`, `~/.ssh` ali domače mape.
- Uporabljaj samo zaupanja vredne projekte.

## Odpravljanje težav

| Težava | Rešitev |
|---|---|
| `useradd: UID 0 is not unique` | gradnjo zaženi kot navaden uporabnik |
| `bind source path does not exist` | zaženi v korenski mapi repozitorija ali najprej izvedi `git init` |
| `.git` je datoteka (worktree, podmodul) | ta način zagona ni podprt, uporabi običajen klon |
| Claude zavrne ukaz | ukaz ni na seznamu `allow`; dodaj ga in znova zgradi image |
| `Permission denied` v `.claude` ali `.m2` | volumen ima drugega lastnika; odstrani ga po navodilih spodaj |

## Odstranitev

```bash
docker volume rm claude-config claude-m2
docker image rm java-cloude-code-container
```

Brisanje `claude-config` trajno odstrani prijavo, nastavitve in zgodovino
sej.
