package shipdemo

import (
	"chain"
	"strings"
	"testing"

	"gno.land/p/nt/testutils/v0"
	"gno.land/p/nt/uassert/v0"
	"gno.land/p/nt/urequire/v0"
	"gno.land/r/shiplog/shiplog"
)

const (
	repo = "https://github.com/example/shipdemo"
	demo = "https://example.com/shipdemo"
)

var (
	mallory  = testutils.TestAddress("mallory")
	reviewer = testutils.TestAddress("reviewer")
	self     = chain.PackageAddress("gno.land/r/shiplog/shipdemo")
)

// The tests share realm state and run in file order.

func TestBeforeStart(cur realm, t *testing.T) {
	// On chain, init records the deployer as admin. A test run has no
	// deployer, so the first test appoints one.
	urequire.False(t, Admin().IsValid(), "no admin is expected before the tests appoint one")
	admin = testutils.TestAddress("admin")

	uassert.Equal(t, uint64(0), ProjectID())
	uassert.Equal(t, 0, Endorsements())
	uassert.False(t, IsEndorsed(0), "a realm that has not started is never endorsed")
	uassert.True(t, strings.Contains(Render(""), "Not started yet."))

	testing.SetRealm(testing.NewUserRealm(Admin()))
	uassert.AbortsWithMessage(t, cur, "shipdemo: call Start first", func() {
		Release(cross(cur), "v0.1.0", "Too early", demo)
	})
}

func TestOnlyAdminCanStart(cur realm, t *testing.T) {
	testing.SetRealm(testing.NewUserRealm(mallory))
	uassert.AbortsWithMessage(t, cur, "shipdemo: only the admin can do this", func() {
		Start(cross(cur), "Ship Demo", "Releases logged from realm code", repo, demo)
	})
	uassert.Equal(t, uint64(0), ProjectID())
}

func TestStart(cur realm, t *testing.T) {
	testing.SetRealm(testing.NewUserRealm(Admin()))

	// ShipLog's validation applies, and a rejected Start leaves no state.
	uassert.AbortsWithMessage(t, cur, `shiplog: project name must not start with "Gno"`, func() {
		Start(cross(cur), "GnoDemo", "Bad name", repo, demo)
	})
	uassert.Equal(t, uint64(0), ProjectID())

	id := Start(cross(cur), "Ship Demo", "Releases logged from realm code", repo, demo)
	urequire.True(t, id != 0)
	uassert.Equal(t, id, ProjectID())

	// The realm owns the project; the admin does not.
	p, ok := shiplog.GetProject(id)
	urequire.True(t, ok)
	uassert.Equal(t, self, p.Owner)
	uassert.True(t, shiplog.CanShip(id, self))
	uassert.False(t, shiplog.CanShip(id, Admin()))

	uassert.AbortsWithMessage(t, cur, "shipdemo: already started as project "+itoa(id), func() {
		Start(cross(cur), "Ship Demo Two", "Second try", repo, demo)
	})
}

func TestRelease(cur realm, t *testing.T) {
	id := ProjectID()

	testing.SetRealm(testing.NewUserRealm(mallory))
	uassert.AbortsWithMessage(t, cur, "shipdemo: only the admin can do this", func() {
		Release(cross(cur), "v6.6.6", "Not mine to ship", demo)
	})
	// Going around this realm does not work either: the realm is the owner.
	uassert.AbortsWithMessage(t, cur, "shiplog: only the project owner or a maintainer can add a milestone", func() {
		shiplog.AddMilestone(cross(cur), id, "Fake release", "Not mine to ship", demo)
	})
	uassert.Equal(t, 0, shiplog.MilestoneCount(id))

	testing.SetRealm(testing.NewUserRealm(Admin()))
	mid := Release(cross(cur), "v0.1.0", "First public version", demo)
	uassert.Equal(t, uint64(1), mid)
	mid = Release(cross(cur), "v0.2.0", "Adds the Render page", demo)
	uassert.Equal(t, uint64(2), mid)

	m, ok := shiplog.LatestMilestone(id)
	urequire.True(t, ok)
	uassert.Equal(t, "Release v0.2.0", m.Title)
	uassert.Equal(t, self, m.Author)
	uassert.Equal(t, 2, shiplog.MilestoneCount(id))
}

func TestEndorsementsAreReadBack(cur realm, t *testing.T) {
	id := ProjectID()
	uassert.Equal(t, 0, Endorsements())
	uassert.True(t, IsEndorsed(0))
	uassert.False(t, IsEndorsed(1))

	testing.SetRealm(testing.NewUserRealm(reviewer))
	shiplog.AddReview(cross(cur), id, 0, shiplog.TagComposability, "Clean example of a realm caller")
	uassert.Equal(t, 0, Endorsements(), "a plain review is not an endorsement")

	shiplog.Endorse(cross(cur), id, 0, "Works as documented")
	shiplog.Endorse(cross(cur), id, 2, "Checked the release on testnet")
	uassert.Equal(t, 2, Endorsements())
	uassert.True(t, IsEndorsed(2))
	uassert.False(t, IsEndorsed(3))
}

func TestRender(t *testing.T) {
	out := Render("")
	for _, want := range []string{
		"- **Project:** [Ship Demo](" + shiplog.ProjectPath(ProjectID()) + ")\n",
		"- **Releases:** 2\n",
		"- **Reviews:** 3\n",
		"- **Endorsements:** 2\n",
		"- **Latest:** Release v0\\.2\\.0\n",
		"[Record a release](/r/shiplog/shipdemo$help&func=Release)",
	} {
		if !strings.Contains(out, want) {
			t.Errorf("render output is missing %q\n--- output ---\n%s", want, out)
		}
	}
}

func itoa(n uint64) string {
	if n == 0 {
		return "0"
	}
	var digits []byte
	for ; n > 0; n /= 10 {
		digits = append([]byte{byte('0' + n%10)}, digits...)
	}
	return string(digits)
}
