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
| Maven 3.9 | gradnja, testi, odvisnosti |
| git | pregled sprememb (samo branje) |

## Zahteve

- Linux ali WSL 2 z delujočim Dockerjem
- račun z dostopom do Claude Code
- projekt, ki je repozitorij git

## Hitri začetek

```bash
git clone https://github.com/spetar/java-cloude-code-container.git
cd java-cloude-code-container
chmod +x cj
sudo ln -s "$PWD/cj" /usr/local/bin/cj
```

Nato v korenski mapi svojega projekta:

```bash
cj
```

Skripta zgradi image in zažene Claude Code. Prva gradnja lahko traja nekaj
minut, naslednje uporabijo predpomnilnik.

## Datoteke

| Datoteka | Namen |
|---|---|
| [`Dockerfile`](Dockerfile) | opis imagea |
| [`managed-settings.json`](managed-settings.json) | dovoljenja za Claude Code |
| [`cj`](cj) | gradnja in zagon z enim ukazom |

## Uporaba skripte cj

```bash
cj                                # privzete različice
cj --resume                       # argumenti se prenesejo v claude
MAVEN_VERSION=3.9.11 cj           # druga različica Mavena
CLAUDE_VERSION=2.1.332 cj         # točna različica Claude Code
```

| Spremenljivka | Privzeto | Namen |
|---|---|---|
| `MAVEN_VERSION` | `3.9.16` | različica iz [arhiva Maven 3](https://archive.apache.org/dist/maven/maven-3/) |
| `CLAUDE_VERSION` | `stable` | `stable`, `latest` ali točna številka |
| `CLAUDE_CACHEBUST` | `0` | nova vrednost izsili ponovno namestitev Claude Code |

Vrednost pred ukazom velja samo za ta zagon. Za trajno nastavitev jo dodaj
v `~/.bashrc`, na primer `export MAVEN_VERSION=3.9.11`.

Image se zgradi ob vsakem zagonu. Če se nič ne spremeni, Docker uporabi
predpomnilnik. Če gradnja ne uspe, se vsebnik ne zažene.

### Prva prijava

1. Odpri izpisani URL v brskalniku na gostitelju.
2. Prijavi se in kopiraj kodo.
3. Kodo prilepi v terminal.

## Razlaga Dockerfile

- **Več faz:** `curl` in druga orodja za namestitev ostanejo v začetnih
  fazah. V končni image se kopirajo samo potrebne datoteke.
- **Faza `download`:** skupna osnova s `curl` za prenos Claude Code in
  Mavena.
- **Faza `claude`:** namesti različico iz `CLAUDE_VERSION`. `cp -L` kopira
  dejanski program namesto simbolne povezave.
- **Faza `jdk`:** `cp -RL` povezave nadomesti z datotekami, da po kopiranju
  ne kažejo v prazno.
- **Faza `maven`:** prenese `MAVEN_VERSION` iz uradnega arhiva in preveri
  kontrolno vsoto SHA-512. Vsota odkrije poškodovan prenos, ne ščiti pa pred
  vdorom v strežnik, ker je na istem mestu kot arhiv.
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

## Ročna gradnja

Skripta `cj` to naredi sama. Brez nje, v mapi z `Dockerfile`, kot navaden uporabnik (ne `root`):

```bash
docker build --build-arg UID=$(id -u) -t java-cloude-code-container .
```

Različici nastaviš z `--build-arg CLAUDE_VERSION=<različica>` in
`--build-arg MAVEN_VERSION=<različica>`.

## Ročni zagon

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

## Preverjanje

Image mora biti že zgrajen.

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
2. Zaženi `cj` in delaj s Claudom.
3. Na gostitelju preglej `git status` in `git diff`.
4. Commit in push naredi na gostitelju.

## Posodabljanje

V mapi z `Dockerfile`:

```bash
docker build --pull --no-cache --build-arg UID=$(id -u) -t java-cloude-code-container .
```

`--pull` prenese nove osnovne image (Debian, Corretto), `--no-cache` pa
znova namesti Claude Code in druge pakete. Če imaš `CLAUDE_VERSION` ali
`MAVEN_VERSION` nastavljen trajno, dodaj isti vrednosti z `--build-arg`.

`stable` in `latest` se brez tega ukaza ne posodabljata sama, ker Docker
obdrži že nameščeno različico.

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
| `cj: Permission denied` | v mapi repozitorija izvedi `chmod +x cj` |
| napaka 404 v fazi `maven` | `MAVEN_VERSION` ne obstaja v arhivu |
| `bind source path does not exist` | zaženi v korenski mapi repozitorija ali najprej izvedi `git init` |
| `.git` je datoteka (worktree, podmodul) | ta način zagona ni podprt, uporabi običajen klon |
| Claude zavrne ukaz | ukaz ni na seznamu `allow`; dodaj ga in znova zgradi image |
| `Permission denied` v `.claude` ali `.m2` | volumen ima drugega lastnika; odstrani ga po navodilih spodaj |

## Odstranitev

```bash
sudo rm /usr/local/bin/cj
docker volume rm claude-config claude-m2
docker image rm java-cloude-code-container
```

Brisanje `claude-config` trajno odstrani prijavo, nastavitve in zgodovino
sej.
