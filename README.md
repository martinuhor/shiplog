# ShipLog

ShipLog is a Gno.land realm where builders ship in public. A builder registers
a project, logs each milestone with a link that proves it, and collects tagged
peer reviews and endorsements. All of it is realm state: there is no backend
and no database, and the realm renders its own pages through gnoweb.

| | |
| --- | --- |
| Target network | Gno.land testnet `onyx-1` (`https://onyx.testnets.gno.land`) |
| Realm path | `gno.land/r/<deployer address>/shiplog` |
| Live deployment | Not deployed yet. See [Deploy to the testnet](#deploy-to-the-testnet). |
| Demo video | Not recorded yet. |

![ShipLog home page](docs/home.png)

![A project page with a milestone, a review and an endorsement](docs/project.png)

The screenshots are from a local chain started with `make dev`.

## The loop

1. **Register** a project: `RegisterProject(name, summary, repoURL, demoURL)`.
2. **Ship**: `AddMilestone(projectID, title, summary, link)` each time
   something is delivered.
3. **Review**: `AddReview(projectID, milestoneID, tag, comment)` with one of
   the tags `EDGE_CASE`, `UX`, `COMPOSABILITY` or `ENDORSE`.
   `Endorse(projectID, milestoneID, comment)` is the shortcut for the last one.
4. **Read**: gnoweb shows the home page, project pages and builder pages, and
   other realms read the same data through exported functions.

## Quick start

You need Go 1.25 or newer, git, make and bash.

```sh
make tools   # builds gno, gnokey and gnodev v1.8.1 into .tools/bin
make test    # unit tests and the golden filetest of both realms
make lint    # type-check and lint
make dev     # local chain with gnoweb on http://127.0.0.1:8888
```

`make tools` pins the toolchain to gno `v1.8.1`, the release that `onyx-1`
runs, so local tests use the same VM and the same library versions as the
testnet. It takes a few minutes the first time and does not touch a gno you
have installed elsewhere.

## Repository layout

```
realms/
  gnowork.toml          workspace marker for the gno tools
  shiplog/              the realm
    doc.gno             package documentation
    types.gno           Project, Milestone, Review and the tag constants
    validate.gno        input validation and limits
    state.gno           storage and internal helpers
    projects.gno        RegisterProject, UpdateProject, SetProjectActive, maintainers
    milestones.gno      AddMilestone
    reviews.gno         AddReview, Endorse
    queries.gno         read functions for other realms and scripts
    render.gno          Render and the markdown pages
    *_test.gno          unit tests
    filetests/          golden test of the whole loop and its pages
  shipdemo/             example realm that builds on ShipLog
scripts/
  deploy.sh             uploads the realms with gnokey
  demo.sh               runs the loop with real transactions
  lib.sh                shared helpers for both scripts
Makefile                tools, test, lint, dev, deploy, demo
```

The sources use the placeholder namespace `gno.land/r/shiplog`. A package path
on Gno.land is fixed in the source, so `scripts/deploy.sh` rewrites the
placeholder to the namespace you deploy under before it uploads.

## Architecture

### State

Everything lives in package-level variables of the realm, which the Gno VM
persists after each successful transaction.

| Variable | Type | Content |
| --- | --- | --- |
| `projects` | AVL tree | project ID to `*projectState` |
| `projectsByName` | AVL tree | lower-case name to project ID (names are unique) |
| `projectsByOwner` | AVL tree | owner address and project ID, for the builder page |
| `recentShips` | slice, at most 10 | the home page feed |
| `total…` counters | int | realm-wide totals |

Each `projectState` holds the `Project` record and four trees of its own:
milestones, reviews, endorsers (who endorsed which target) and maintainers.
Because every project has its own trees, a busy project does not slow down
reads or writes on the others, and every operation costs O(log n).

IDs are sequential and deterministic. Project IDs are global and start at 1.
Milestone and review IDs are numbered per project and start at 1. A review
with `MilestoneID` 0 is about the project as a whole.

### Records

```go
type Project struct {
	ID               uint64
	Owner            address
	Name, Summary    string
	RepoURL, DemoURL string
	CreatedAt        int64 // Unix seconds of the block
	Height           int64 // block height
	Active           bool
	MilestoneCount   int
	ReviewCount      int // includes endorsements
	EndorsementCount int // project and milestone endorsements
	LastShipAt       int64
}

type Milestone struct {
	ID, ProjectID     uint64
	Author            address
	Title, Summary    string
	Link              string
	Timestamp, Height int64
	ReviewCount       int
	EndorsementCount  int
}

type Review struct {
	ID, ProjectID     uint64
	MilestoneID       uint64 // 0 for a project-level review
	Reviewer          address
	Tag, Comment      string
	Timestamp, Height int64
}
```

### Rules the realm enforces

Every rejected call panics with a message that starts with `shiplog: ` and
says what to change, for example `shiplog: project name must not start with
"Gno"`. A panic reverts the whole transaction.

- **Names**: 2 to 40 characters from `A-Z a-z 0-9 . _ -` and single spaces,
  starting with a letter or digit, unique when letter case is ignored, and not
  starting with "Gno" in any letter case.
- **Text**: summaries up to 280 characters, titles up to 80, comments up to
  1000. Fields must not be empty and must not contain control characters.
  Comments may span several lines.
- **Links**: absolute `http://` or `https://` URLs of at most 200 characters,
  without spaces, quotes or brackets.
- **Access**: only the owner updates or archives a project and manages its
  maintainers (at most 20). The owner and maintainers add milestones. Anyone
  reviews.
- **Endorsements**: one per address for each target (the project, and each
  milestone separately). The owner and maintainers cannot endorse their own
  project.
- **Archived projects** stay readable and accept no new milestones or reviews.
- **Callers** are identified with `cur.Previous().Address()`, so a project can
  be owned by a user account or by another realm.

### Rendering

`Render(path)` returns markdown for gnoweb:

| Path | Page |
| --- | --- |
| `` (empty) | totals, latest ships, all projects (10 per page, `?page=N`) |
| `project/{id}` | details, the newest 5 milestones and 5 reviews, action links |
| `project/{id}/milestones` | all milestones, 10 per page |
| `project/{id}/reviews` | all reviews, 10 per page |
| `builder/{address}` | the projects an address owns |

The action links open gnoweb's transaction form with the project and
milestone IDs filled in.

User text is always escaped before it reaches a page. Review comments are
shown as plain text inside a quote: a comment cannot add a link, an image, a
heading, a table or HTML to the page. `render_test.gno` checks this with
hostile input.

## Realm functions

Functions that change state take `cur realm` as their first parameter; with
`gnokey maketx call` you pass only the remaining arguments.

### Writing

| Function | Who | Effect |
| --- | --- | --- |
| `RegisterProject(name, summary, repoURL, demoURL) uint64` | anyone | registers a project owned by the caller, returns its ID |
| `UpdateProject(projectID, summary, repoURL, demoURL)` | owner | replaces the summary and links |
| `SetProjectActive(projectID, active)` | owner | archives or reopens a project |
| `AddMaintainer(projectID, maintainer)` | owner | lets another address ship milestones |
| `RemoveMaintainer(projectID, maintainer)` | owner | revokes that |
| `AddMilestone(projectID, title, summary, link) uint64` | owner, maintainer | records a milestone, returns its ID |
| `AddReview(projectID, milestoneID, tag, comment) uint64` | anyone | records a review, returns its ID |
| `Endorse(projectID, milestoneID, comment) uint64` | anyone but the team | `AddReview` with the `ENDORSE` tag |

Tags are matched without regard to letter case or separators, so `EdgeCase`,
`edge-case` and `EDGE_CASE` are the same tag.

Each write emits an event (`ProjectRegistered`, `ProjectUpdated`,
`ProjectStatusChanged`, `MaintainerAdded`, `MaintainerRemoved`,
`MilestoneAdded`, `ReviewAdded`) that indexers can follow.

### Reading

All read functions return copies, never references to realm state. List
functions take an offset and a limit, and return at most 50 records per call.

| Function | Returns |
| --- | --- |
| `Stats()` | project, milestone, review and endorsement totals |
| `ProjectCount()` | number of projects; IDs run from 1 to this number |
| `GetProject(id)` | `(Project, bool)` |
| `ProjectIDByName(name)` | `(uint64, bool)` |
| `ListProjects(offset, limit)` | projects, newest first |
| `ListProjectsByOwner(owner, offset, limit)` | an owner's projects, oldest first |
| `ProjectPath(id)` | the gnoweb path of the project page |
| `IsActive(id)` | whether the project exists and is not archived |
| `MilestoneCount(id)`, `ReviewCount(id)`, `EndorsementCount(id)` | counters, 0 for an unknown project |
| `GetMilestone(projectID, milestoneID)` | `(Milestone, bool)` |
| `LatestMilestone(projectID)` | `(Milestone, bool)` |
| `ListMilestones(projectID, offset, limit)` | milestones, newest first |
| `GetReview(projectID, reviewID)` | `(Review, bool)` |
| `ListReviews(projectID, offset, limit)` | reviews, newest first |
| `HasEndorsed(projectID, milestoneID, addr)` | whether `addr` endorsed that target |
| `IsMaintainer(projectID, addr)`, `CanShip(projectID, addr)` | permissions |
| `Maintainers(projectID)` | maintainer addresses |
| `Tags()` | the accepted tags |
| `Render(path)` | the markdown page |

## Building on ShipLog

Another realm calls the same functions. `realms/shipdemo` is a complete
example with tests: it registers itself as a project, records each release as
a milestone from its own code, and reads its endorsement count back.

```go
import "gno.land/r/<namespace>/shiplog"

// The calling realm becomes the owner of the project.
func Start(cur realm) {
	projectID = shiplog.RegisterProject(cross(cur), "Tally", "On-chain polls",
		"https://github.com/alice/tally", "https://example.com/tally")
}

// Ship from code.
func Release(cur realm, version, notes, link string) {
	shiplog.AddMilestone(cross(cur), projectID, "Release "+version, notes, link)
}

// Gate a feature on reputation.
func IsTrusted() bool {
	return shiplog.EndorsementCount(projectID) >= 3
}
```

A script or indexer reads the same functions without a transaction:

```sh
gnokey query vm/qeval -remote https://rpc.onyx.testnets.gno.land:443 \
  -data 'gno.land/r/<namespace>/shiplog.EndorsementCount(1)'
gnokey query vm/qrender -remote https://rpc.onyx.testnets.gno.land:443 \
  -data 'gno.land/r/<namespace>/shiplog:project/1'
```

## Testing step by step

### 1. Unit tests and the golden test

```sh
make tools
make test
make lint
```

`make test` runs 31 unit tests for ShipLog, 6 for shipdemo, and a filetest
that runs the whole loop from another package and compares every rendered
page with the expected output stored in the file. After an intended change to
a page, `make golden` rewrites that expected output.

### 2. Real transactions on a local chain

Terminal 1 starts a chain that already contains both realms:

```sh
make dev
```

Open <http://127.0.0.1:8888>. In terminal 2, import the development account
that gnodev funds at startup. Its seed phrase is public, so never use it on a
real network:

```sh
export PATH="$PWD/.tools/bin:$PATH"
gnokey add -recover test1
# seed phrase:
# source bonus chronic canvas draft south burst lottery vacant surface solve
# popular case indicate oppose farm nothing bullet exhibit title speed wink
# action roast
```

Then run the loop. The script prints each transaction and then the project
page:

```sh
KEY=test1 NAMESPACE=shiplog CHAIN_ID=dev REMOTE=127.0.0.1:26657 \
  WEB=http://127.0.0.1:8888 REPO_URL=https://github.com/you/shiplog \
  scripts/demo.sh
```

With one key the owner posts the review and the endorsement is skipped,
because owners cannot endorse their own project. To see an endorsement, create
a second key with `gnokey add reviewer`, restart the chain with
`make dev DEV_ARGS="-add-account <reviewer address>=100000000ugnot"`, and add
`REVIEWER_KEY=reviewer` to the command above.

You can also send single calls:

```sh
gnokey maketx call -pkgpath gno.land/r/shiplog/shiplog -func AddMilestone \
  -args 1 -args "Second ship" -args "What changed" -args "https://example.com/proof" \
  -gas-wanted 30000000 -gas-fee 50000ugnot -max-deposit 2000000ugnot \
  -broadcast -chainid dev -remote 127.0.0.1:26657 test1
```

To check the rules, try a call that must fail, such as registering a project
named `GnoThing`, adding a milestone to a project you do not own, or endorsing
the same milestone twice.

## Deploy to the testnet

### 1. Create a key and fund it

```sh
export PATH="$PWD/.tools/bin:$PATH"
gnokey add shiplog-deployer      # write the seed phrase down
gnokey list                      # shows the g1… address of the key
```

Request testnet GNOT for that address from the Onyx faucet at
<https://faucet.gno.land>, then check that it arrived:

```sh
gnokey query bank/balances/<your g1 address> \
  -remote https://rpc.onyx.testnets.gno.land:443
```

Deploying ShipLog and running the demo once takes about 10 GNOT. Most of it
is a storage deposit, see [Costs](#costs).

### 2. Deploy

```sh
KEY=shiplog-deployer DRY_RUN=1 scripts/deploy.sh   # simulate, send nothing
KEY=shiplog-deployer scripts/deploy.sh             # deploy ShipLog
```

The realm is deployed to `gno.land/r/<your g1 address>/shiplog`. Every account
may deploy under its own address without registering a namespace. To use a
namespace you have registered, add `NAMESPACE=<name>`. To also deploy the
example realm, run `KEY=shiplog-deployer PACKAGES=shipdemo scripts/deploy.sh`
afterwards.

A package path can be deployed once and its code cannot be changed
afterwards. `gnokey` asks for the key password on each transaction.

The script is a wrapper around one command per realm. It runs this after
copying the realm to `build/shiplog` without its tests and replacing
`gno.land/r/shiplog/` with your namespace:

```sh
gnokey maketx addpkg \
  -pkgpath gno.land/r/<namespace>/shiplog \
  -pkgdir build/shiplog \
  -gas-wanted 100000000 -gas-fee 200000ugnot -max-deposit 20000000ugnot \
  -broadcast -chainid onyx-1 \
  -remote https://rpc.onyx.testnets.gno.land:443 \
  shiplog-deployer
```

### 3. Run the loop with real transactions

```sh
KEY=shiplog-deployer REVIEWER_KEY=<second funded key> \
  REPO_URL=https://github.com/<you>/shiplog scripts/demo.sh
```

This registers ShipLog itself as the first project, ships a milestone, and
posts a review and an endorsement from the second key. Without `REVIEWER_KEY`
the owner posts the review and the endorsement is skipped. Run
`head -40 scripts/demo.sh` for the settings that change the texts.

The realm is then live at
`https://onyx.testnets.gno.land/r/<namespace>/shiplog`. Other people can use
the action links on the pages to send their own transactions.

### Costs

Gno.land charges gas plus a refundable storage deposit of 100 ugnot per byte
written. These figures were measured with real transactions on a local chain
running the same gno release as `onyx-1`; expect small differences on the
testnet.

| Transaction | Gas used | Storage | Cost |
| --- | --- | --- | --- |
| Deploy `shiplog` | 65.5 M | 76.6 kB | about 7.9 GNOT |
| Deploy `shipdemo` | 14.4 M | 11.0 kB | about 1.3 GNOT |
| `RegisterProject` | 15 to 18 M | 6.7 to 9.8 kB | 0.7 to 1.0 GNOT |
| `AddMilestone` | 12 to 16 M | 2.5 to 7.5 kB | 0.3 to 0.8 GNOT |
| `AddReview` | 10 to 12 M | 2 to 3.5 kB | 0.2 to 0.4 GNOT |
| `Endorse` | 10 to 13 M | 3.9 to 5.3 kB | 0.4 to 0.6 GNOT |

The first record of a kind in a project costs more than later ones. The Onyx
faucet hands out 100 GNOT or more per request.

## Design decisions

- **Tags follow the data model**: `EDGE_CASE`, `UX`, `COMPOSABILITY` and
  `ENDORSE`. An endorsement is a review with the `ENDORSE` tag, which keeps
  one review type and one list, and `Endorse` is the one-call form of the
  endorsement toggle.
- **No self-endorsement and no repeats**, so the endorsement count means
  "distinct peers vouched for this" and stays useful as a signal for other
  realms.
- **Comments are plain text.** Allowing markdown in comments would let a
  reviewer put links and images on someone else's project page.
- **Names are unique**, so a project can be found by name and cannot be
  impersonated with different letter case.
- **Records are append-only.** Milestones and reviews cannot be edited or
  deleted; a project can only update its summary and links, or be archived.
- **Out of scope**, as in the product requirements: tokens, escrow, dispute
  handling, off-chain services and a separate web frontend. gnoweb is the UI.

## Before submitting

- [ ] Deploy to `onyx-1` and put the realm link in the table at the top.
- [ ] Run `scripts/demo.sh` against the deployment so the page shows real
      transactions.
- [ ] Record the demo video and link it in the table at the top.
- [ ] Publish this repository and use its URL as `REPO_URL`.
- [ ] Check that the project name and description in the submission do not
      start with "Gno".
