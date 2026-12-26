# Taccuino

Le skill di un repository: le sue, e quelle che prende da altri, coi flake.

Il taccuino era il quaderno di modelli di una bottega: ci si ricopiavano i disegni degli altri per
averli sottomano. Qui è lo stesso: una skill di un altro si copia, si sa da dove viene, e un
controllo dice se la copia è ancora quella.

**La guida:** <https://avit-io.github.io/taccuino/> (in `guida/`, `nix build ./test#site`).

Una [skill](https://agentskills.io) è una cartella con un `SKILL.md`: dice a un agente come si fa un
lavoro. Dentro il repository è una cartella come le altre: per usarla non serve né Nix né Taccuino.

## Dare una skill

Sta in `.agents/skills/NOME`, dove il suo repository già la usa. Il flake dice quali offre:

```nix
lib.skills.law-first = ./.agents/skills/law-first;
```

## Prenderne

```nix
inputs.taccuino.url = "github:avit-io/taccuino";
# Un repository senza flake va bene lo stesso.
inputs.altri = { url = "github:anthropics/skills"; flake = false; };

# in outputs:
skills = taccuino.lib.compose pkgs {
  root = ./.;
  from.law-first = sinopia.lib.skills.law-first;
  from.pdf = "${altri}/skills/pdf";
};

packages.${system}.skills = skills.program;
checks.${system}.skills = skills.check;
```

| Quando                              | Che cosa fai                                                |
|-------------------------------------|-------------------------------------------------------------|
| ne scrivi una tua                   | `.agents/skills/NOME/SKILL.md`, poi `nix run .#skills`      |
| ne prendi una, o la togli           | una riga in `from`, poi `nix run .#skills`                  |
| vuoi la versione nuova              | `nix flake update sinopia`, poi `nix run .#skills`          |
| sempre, alla fine                   | leggi il diff, `git add`, commit                            |

`nix run .#skills` copia quelle degli altri accanto alle tue, scrive in `.agents/external-skills` i
loro nomi, ognuno col sigillo della copia, e mette in `.claude/skills` un link a ognuna, perché
Claude Code guarda lì. `nix flake check` è rosso se una copia non è quella di `flake.lock`, se è
stata ritoccata qui, o se una tua è fatta male.

Il disegno, con le leggi, le scelte e i limiti, è in [docs/design.org](docs/design.org).

## Provarlo

```
nix flake check ./test
```

Le leggi da sole, senza costruire niente: `bash test/laws.sh PROGRAMMA`.

## Licenza

Taccuino è software libero: lo puoi ridistribuire e modificare secondo la GNU Lesser General Public
License, versione 3 o, a tua scelta, una successiva. È distribuito senza alcuna garanzia. Il testo è
in [COPYING.LESSER](COPYING.LESSER), e in [COPYING](COPYING) c'è quello della GNU General Public
License, a cui la prima si aggiunge.
