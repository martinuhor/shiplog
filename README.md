# ShipLog

A public log for projects on Gno.land. Register a project, add a milestone when you ship, and other people leave a tagged review or an endorsement. The realm stores the records and renders the pages.

Live on onyx-1: [onyx.testnets.gno.land/r/g1ekzkpuu2d8yk5l3cp5lr5fgvetv639lqegn3gu/shiplog](https://onyx.testnets.gno.land/r/g1ekzkpuu2d8yk5l3cp5lr5fgvetv639lqegn3gu/shiplog)

The project on that page was registered, shipped, reviewed, and endorsed with transactions on 8 December 2026. [Demo video](https://www.loom.com/share/d64e7967e1ce4424ab1ed001b4036686).

![Home page](docs/home.png)

![Project page](docs/project.png)

## Pages

The home page lists recent milestones and every project. A project page shows its milestones and reviews. `builder/<address>` lists the projects that address owns.

"Review this milestone" and the other green links open gnoweb's call form with the ids already filled in. Comments are rendered as plain text, so a review cannot insert links or HTML into the page.

## Calls

Functions that change state take `cur realm` as the first argument. `gnokey maketx call` does not pass that argument.

| Call | Who can use it |
| --- | --- |
| `RegisterProject(name, summary, repoURL, demoURL)` | anyone; the caller owns the project |
| `AddMilestone(projectID, title, summary, link)` | the owner, or a maintainer |
| `AddReview(projectID, milestoneID, tag, comment)` | anyone |
| `Endorse(projectID, milestoneID, comment)` | anyone except the owner and maintainers |

A `milestoneID` of 0 means the review is about the project itself. The tags are `EDGE_CASE`, `UX`, `COMPOSABILITY`, and `ENDORSE`. Letter case and dashes are ignored, so `edge-case` is accepted.

Each address can endorse a project or a milestone once. Names are unique, 2 to 40 characters, and cannot start with "Gno". An archived project stays readable and accepts nothing new.

Other code reads the same data with `GetProject`, `ListProjects`, `EndorsementCount`, and `Render`. List calls return at most 50 rows. `realms/shipdemo` is a small realm that registers itself and records a release through these calls.

## Develop

Requires Go 1.25 or newer.

```sh
make tools
make test
make lint
make dev
```

`make tools` builds gno v1.8.1 into `.tools/bin`. That is the release onyx-1 runs. `make dev` serves the realms at <http://127.0.0.1:8888>.

The local chain funds gnodev's public account `test1`. Do not use this seed on a shared network:

```text
source bonus chronic canvas draft south burst lottery vacant surface solve popular case indicate oppose farm nothing bullet exhibit title speed wink action roast
```

```sh
export PATH="$PWD/.tools/bin:$PATH"
gnokey add -recover test1

KEY=test1 NAMESPACE=shiplog CHAIN_ID=dev REMOTE=127.0.0.1:26657 \
  WEB=http://127.0.0.1:8888 REPO_URL=https://github.com/martinuhor/shiplog \
  scripts/demo.sh
```

With one key, the owner can register and review. An endorsement needs a second key.

## Deploy

This repository is already deployed at the link above. A package path can be uploaded once, and the code at that path cannot be changed later.

To deploy another copy, fund a key at <https://faucet.gno.land> (choose Onyx Faucet), then:

```sh
export PATH="$PWD/.tools/bin:$PATH"
KEY=<key name> DRY_RUN=1 scripts/deploy.sh
KEY=<key name> scripts/deploy.sh
```

The script copies `realms/shiplog` to `build/shiplog`, leaves the tests out, and rewrites the placeholder namespace `gno.land/r/shiplog` to `gno.land/r/<your address>/shiplog`. `gnokey` asks for the key password on each transaction. Both keys in one run need the same password, because `KEY_PASSWORD_FILE` is a single file.

On onyx-1 the upload used 53.3 million gas and cost 7.86 GNOT. Almost all of that is the storage deposit, 100 ugnot per byte. The four calls that created the first project cost 0.73, 0.80, 0.25, and 0.44 GNOT.
