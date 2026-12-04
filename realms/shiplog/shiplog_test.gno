package shiplog

import (
	"strings"
	"testing"

	"gno.land/p/nt/testutils/v0"
	"gno.land/p/nt/uassert/v0"
	"gno.land/p/nt/urequire/v0"
)

var (
	alice = testutils.TestAddress("alice")
	bob   = testutils.TestAddress("bob")
	carol = testutils.TestAddress("carol")
	dave  = testutils.TestAddress("dave")
)

const (
	repo = "https://github.com/example/project"
	demo = "https://example.com/demo"
)

func TestRegisterProject(cur realm, t *testing.T) {
	testing.SetHeight(100)
	before := ProjectCount()

	testing.SetRealm(testing.NewUserRealm(alice))
	id := RegisterProject(cross(cur), "  Tally  ", " On-chain polls ", repo, demo)

	uassert.Equal(t, before+1, ProjectCount())
	p, ok := GetProject(id)
	urequire.True(t, ok, "project should exist")
	uassert.Equal(t, id, p.ID)
	uassert.Equal(t, alice, p.Owner)
	uassert.Equal(t, "Tally", p.Name, "name should be trimmed")
	uassert.Equal(t, "On-chain polls", p.Summary, "summary should be trimmed")
	uassert.Equal(t, repo, p.RepoURL)
	uassert.Equal(t, demo, p.DemoURL)
	uassert.Equal(t, int64(100), p.Height)
	uassert.True(t, p.CreatedAt > 0, "creation time should be set")
	uassert.True(t, p.Active)
	uassert.Equal(t, 0, p.MilestoneCount)
	uassert.Equal(t, 0, p.ReviewCount)
	uassert.Equal(t, 0, p.EndorsementCount)
	uassert.True(t, IsActive(id))

	// IDs are sequential.
	testing.SetRealm(testing.NewUserRealm(bob))
	next := RegisterProject(cross(cur), "Tally Two", "A test project", repo, demo)
	uassert.Equal(t, id+1, next)

	// The name index ignores letter case.
	got, ok := ProjectIDByName("tAlLy")
	uassert.True(t, ok)
	uassert.Equal(t, id, got)
	_, ok = ProjectIDByName("no such project")
	uassert.False(t, ok)
}

func TestProjectPath(t *testing.T) {
	uassert.Equal(t, "/r/shiplog/shiplog:project/7", ProjectPath(7))
}

func TestGetProjectMissing(t *testing.T) {
	_, ok := GetProject(0)
	uassert.False(t, ok)
	_, ok = GetProject(999999)
	uassert.False(t, ok)
	uassert.False(t, IsActive(999999))
	uassert.Equal(t, 0, MilestoneCount(999999))
	uassert.Equal(t, 0, ReviewCount(999999))
	uassert.Equal(t, 0, EndorsementCount(999999))
}

func TestRegisterProjectRejectsBadInput(cur realm, t *testing.T) {
	testing.SetRealm(testing.NewUserRealm(alice))
	long := strings.Repeat("a", 300)

	cases := []struct {
		label                        string
		name, summary, repoURL, demo string
		want                         string
	}{
		{"empty name", "", "s", repo, demo, "shiplog: project name must not be empty"},
		{"blank name", "   ", "s", repo, demo, "shiplog: project name must not be empty"},
		{"short name", "x", "s", repo, demo, "shiplog: project name is shorter than 2 characters"},
		{"long name", long[:41], "s", repo, demo, "shiplog: project name is longer than 40 characters"},
		{"gno prefix", "Gnome", "s", repo, demo, `shiplog: project name must not start with "Gno"`},
		{"gno prefix lower", "gnoShip", "s", repo, demo, `shiplog: project name must not start with "Gno"`},
		{"gno prefix upper", "GNO-Ship", "s", repo, demo, `shiplog: project name must not start with "Gno"`},
		{"markdown in name", "[x](y)", "s", repo, demo, "shiplog: project name may only contain letters, digits, spaces, '.', '_' and '-'"},
		{"non-ASCII name", "Tallý", "s", repo, demo, "shiplog: project name may only contain letters, digits, spaces, '.', '_' and '-'"},
		{"leading dash", "-tally", "s", repo, demo, "shiplog: project name must start with a letter or digit"},
		{"double space", "Tally  Three", "s", repo, demo, "shiplog: project name must not contain consecutive spaces"},
		{"newline in name", "Tal\nly", "s", repo, demo, "shiplog: project name must be a single line without control characters"},
		{"empty summary", "Valid Name", "", repo, demo, "shiplog: summary must not be empty"},
		{"long summary", "Valid Name", long[:281], repo, demo, "shiplog: summary is longer than 280 characters"},
		{"multi-line summary", "Valid Name", "a\nb", repo, demo, "shiplog: summary must be a single line without control characters"},
		{"empty repo", "Valid Name", "s", "", demo, "shiplog: repo URL must not be empty"},
		{"repo without scheme", "Valid Name", "s", "github.com/a/b", demo, "shiplog: repo URL must start with https:// or http://"},
		{"javascript repo", "Valid Name", "s", "javascript:alert(1)", demo, "shiplog: repo URL must start with https:// or http://"},
		{"repo without host", "Valid Name", "s", "https://", demo, "shiplog: repo URL is missing a host"},
		{"repo with space", "Valid Name", "s", "https://a.b/c d", demo, "shiplog: repo URL contains a character that is not allowed in a URL"},
		{"repo with paren", "Valid Name", "s", "https://a.b/c)", demo, "shiplog: repo URL contains a character that is not allowed in a URL"},
		{"long repo", "Valid Name", "s", "https://a.b/" + long[:200], demo, "shiplog: repo URL is longer than 200 characters"},
		{"empty demo", "Valid Name", "s", repo, "", "shiplog: demo URL must not be empty"},
		{"ftp demo", "Valid Name", "s", repo, "ftp://a.b/c", "shiplog: demo URL must start with https:// or http://"},
	}

	before := ProjectCount()
	for _, tc := range cases {
		uassert.AbortsWithMessage(t, cur, tc.want, func() {
			RegisterProject(cross(cur), tc.name, tc.summary, tc.repoURL, tc.demo)
		}, tc.label)
	}
	uassert.Equal(t, before, ProjectCount(), "rejected registrations must not be stored")
}

func TestRegisterProjectAcceptsLimits(cur realm, t *testing.T) {
	testing.SetRealm(testing.NewUserRealm(alice))
	name := "L" + strings.Repeat("x", MaxNameLen-1)
	summary := strings.Repeat("é", MaxSummaryLen) // limits count characters, not bytes
	url := "https://a.b/" + strings.Repeat("p", MaxURLLen-len("https://a.b/"))

	id := RegisterProject(cross(cur), name, summary, url, "http://localhost:8888/r/demo")
	p, _ := GetProject(id)
	uassert.Equal(t, name, p.Name)
	uassert.Equal(t, summary, p.Summary)
	uassert.Equal(t, url, p.RepoURL)
}

func TestRegisterProjectDuplicateName(cur realm, t *testing.T) {
	testing.SetRealm(testing.NewUserRealm(alice))
	RegisterProject(cross(cur), "Dup Check", "A test project", repo, demo)

	testing.SetRealm(testing.NewUserRealm(bob))
	uassert.AbortsWithMessage(t, cur, "shiplog: a project with this name is already registered", func() {
		RegisterProject(cross(cur), "dup check", "Another", repo, demo)
	})
}

func TestUpdateProject(cur realm, t *testing.T) {
	testing.SetRealm(testing.NewUserRealm(alice))
	id := RegisterProject(cross(cur), "Update Me", "A test project", repo, demo)

	testing.SetRealm(testing.NewUserRealm(bob))
	uassert.AbortsWithMessage(t, cur, "shiplog: only the project owner can do this", func() {
		UpdateProject(cross(cur), id, "Hijacked", repo, demo)
	})

	testing.SetRealm(testing.NewUserRealm(alice))
	uassert.AbortsWithMessage(t, cur, "shiplog: summary must not be empty", func() {
		UpdateProject(cross(cur), id, "", repo, demo)
	})
	uassert.AbortsWithMessage(t, cur, "shiplog: project 999999 not found", func() {
		UpdateProject(cross(cur), 999999, "s", repo, demo)
	})

	UpdateProject(cross(cur), id, "New summary", "https://new.example/repo", "https://new.example/demo")
	p, _ := GetProject(id)
	uassert.Equal(t, "New summary", p.Summary)
	uassert.Equal(t, "https://new.example/repo", p.RepoURL)
	uassert.Equal(t, "https://new.example/demo", p.DemoURL)
	uassert.Equal(t, "Update Me", p.Name, "the name is not editable")
	uassert.Equal(t, alice, p.Owner)
}

func TestArchiveProject(cur realm, t *testing.T) {
	testing.SetRealm(testing.NewUserRealm(alice))
	id := RegisterProject(cross(cur), "Archive Me", "A test project", repo, demo)
	AddMilestone(cross(cur), id, "v1", "First", demo)

	testing.SetRealm(testing.NewUserRealm(bob))
	uassert.AbortsWithMessage(t, cur, "shiplog: only the project owner can do this", func() {
		SetProjectActive(cross(cur), id, false)
	})

	testing.SetRealm(testing.NewUserRealm(alice))
	SetProjectActive(cross(cur), id, false)
	uassert.False(t, IsActive(id))

	archived := "shiplog: project " + utoa(id) + " is archived"
	uassert.AbortsWithMessage(t, cur, archived, func() {
		AddMilestone(cross(cur), id, "v2", "Second", demo)
	})
	testing.SetRealm(testing.NewUserRealm(bob))
	uassert.AbortsWithMessage(t, cur, archived, func() {
		AddReview(cross(cur), id, 0, TagUX, "Too late")
	})
	uassert.AbortsWithMessage(t, cur, archived, func() {
		Endorse(cross(cur), id, 1, "Too late")
	})

	// Archived projects stay readable.
	p, ok := GetProject(id)
	uassert.True(t, ok)
	uassert.Equal(t, 1, p.MilestoneCount)

	// Reopening restores write access.
	testing.SetRealm(testing.NewUserRealm(alice))
	SetProjectActive(cross(cur), id, true)
	uassert.True(t, IsActive(id))
	uassert.Equal(t, uint64(2), AddMilestone(cross(cur), id, "v2", "Second", demo))
}

func TestMaintainers(cur realm, t *testing.T) {
	testing.SetRealm(testing.NewUserRealm(alice))
	id := RegisterProject(cross(cur), "Team Project", "A test project", repo, demo)

	// Only the owner manages maintainers.
	testing.SetRealm(testing.NewUserRealm(bob))
	uassert.AbortsWithMessage(t, cur, "shiplog: only the project owner can do this", func() {
		AddMaintainer(cross(cur), id, bob)
	})
	uassert.AbortsWithMessage(t, cur, "shiplog: only the project owner or a maintainer can add a milestone", func() {
		AddMilestone(cross(cur), id, "v1", "Not mine", demo)
	})

	testing.SetRealm(testing.NewUserRealm(alice))
	uassert.AbortsWithMessage(t, cur, "shiplog: maintainer is not a valid address", func() {
		AddMaintainer(cross(cur), id, address("not-an-address"))
	})
	uassert.AbortsWithMessage(t, cur, "shiplog: the owner is already allowed to ship", func() {
		AddMaintainer(cross(cur), id, alice)
	})
	AddMaintainer(cross(cur), id, bob)
	uassert.AbortsWithMessage(t, cur, "shiplog: address is already a maintainer", func() {
		AddMaintainer(cross(cur), id, bob)
	})

	uassert.True(t, IsMaintainer(id, bob))
	uassert.False(t, IsMaintainer(id, alice), "the owner is not listed as a maintainer")
	uassert.True(t, CanShip(id, alice))
	uassert.True(t, CanShip(id, bob))
	uassert.False(t, CanShip(id, carol))
	uassert.Equal(t, 1, len(Maintainers(id)))
	uassert.Equal(t, bob, Maintainers(id)[0])

	// A maintainer can ship but cannot manage the project.
	testing.SetRealm(testing.NewUserRealm(bob))
	mid := AddMilestone(cross(cur), id, "v1", "Shipped by a maintainer", demo)
	m, _ := GetMilestone(id, mid)
	uassert.Equal(t, bob, m.Author)
	uassert.AbortsWithMessage(t, cur, "shiplog: only the project owner can do this", func() {
		AddMaintainer(cross(cur), id, carol)
	})
	uassert.AbortsWithMessage(t, cur, "shiplog: only the project owner can do this", func() {
		UpdateProject(cross(cur), id, "s", repo, demo)
	})

	// Removal revokes the right to ship.
	testing.SetRealm(testing.NewUserRealm(alice))
	RemoveMaintainer(cross(cur), id, bob)
	uassert.False(t, IsMaintainer(id, bob))
	uassert.AbortsWithMessage(t, cur, "shiplog: address is not a maintainer", func() {
		RemoveMaintainer(cross(cur), id, bob)
	})
	testing.SetRealm(testing.NewUserRealm(bob))
	uassert.AbortsWithMessage(t, cur, "shiplog: only the project owner or a maintainer can add a milestone", func() {
		AddMilestone(cross(cur), id, "v2", "No longer allowed", demo)
	})
}

func TestMaintainerLimit(cur realm, t *testing.T) {
	testing.SetRealm(testing.NewUserRealm(alice))
	id := RegisterProject(cross(cur), "Crowded Project", "A test project", repo, demo)
	for i := 0; i < MaxMaintainers; i++ {
		AddMaintainer(cross(cur), id, testutils.TestAddress("maintainer"+itoa(i)))
	}
	uassert.AbortsWithMessage(t, cur, "shiplog: project already has 20 maintainers", func() {
		AddMaintainer(cross(cur), id, bob)
	})
}

func TestAddMilestone(cur realm, t *testing.T) {
	testing.SetRealm(testing.NewUserRealm(alice))
	id := RegisterProject(cross(cur), "Shipping Project", "A test project", repo, demo)
	testing.SetRealm(testing.NewUserRealm(bob))
	other := RegisterProject(cross(cur), "Other Project", "A test project", repo, demo)
	_, totalBefore, _, _ := Stats()

	_, ok := LatestMilestone(id)
	uassert.False(t, ok, "no milestone yet")

	testing.SetHeight(250)
	testing.SetRealm(testing.NewUserRealm(alice))
	m1 := AddMilestone(cross(cur), id, " Testnet deploy ", " Realm is live ", "https://example.com/tx/1")
	m2 := AddMilestone(cross(cur), id, "Reviews", "AddReview works", "https://example.com/tx/2")
	uassert.Equal(t, uint64(1), m1, "milestone IDs start at 1")
	uassert.Equal(t, uint64(2), m2)

	// Numbering is per project.
	testing.SetRealm(testing.NewUserRealm(bob))
	uassert.Equal(t, uint64(1), AddMilestone(cross(cur), other, "v0", "Hello", demo))

	m, ok := GetMilestone(id, m1)
	urequire.True(t, ok)
	uassert.Equal(t, m1, m.ID)
	uassert.Equal(t, id, m.ProjectID)
	uassert.Equal(t, alice, m.Author)
	uassert.Equal(t, "Testnet deploy", m.Title)
	uassert.Equal(t, "Realm is live", m.Summary)
	uassert.Equal(t, "https://example.com/tx/1", m.Link)
	uassert.Equal(t, int64(250), m.Height)
	uassert.True(t, m.Timestamp > 0)

	p, _ := GetProject(id)
	uassert.Equal(t, 2, p.MilestoneCount)
	uassert.Equal(t, 2, MilestoneCount(id))
	uassert.Equal(t, m.Timestamp, p.LastShipAt)

	latest, ok := LatestMilestone(id)
	uassert.True(t, ok)
	uassert.Equal(t, m2, latest.ID)
	uassert.Equal(t, "Reviews", latest.Title)

	_, totalAfter, _, _ := Stats()
	uassert.Equal(t, totalBefore+3, totalAfter)

	_, ok = GetMilestone(id, 3)
	uassert.False(t, ok)
	_, ok = GetMilestone(id, 0)
	uassert.False(t, ok)
	_, ok = GetMilestone(999999, 1)
	uassert.False(t, ok)
}

func TestAddMilestoneRejectsBadInput(cur realm, t *testing.T) {
	testing.SetRealm(testing.NewUserRealm(alice))
	id := RegisterProject(cross(cur), "Strict Project", "A test project", repo, demo)
	long := strings.Repeat("a", 300)

	cases := []struct {
		label                string
		projectID            uint64
		title, summary, link string
		want                 string
	}{
		{"unknown project", 999999, "t", "s", demo, "shiplog: project 999999 not found"},
		{"project zero", 0, "t", "s", demo, "shiplog: project 0 not found"},
		{"empty title", id, " ", "s", demo, "shiplog: milestone title must not be empty"},
		{"long title", id, long[:81], "s", demo, "shiplog: milestone title is longer than 80 characters"},
		{"empty summary", id, "t", "", demo, "shiplog: milestone summary must not be empty"},
		{"long summary", id, "t", long[:281], demo, "shiplog: milestone summary is longer than 280 characters"},
		{"empty link", id, "t", "s", "", "shiplog: milestone link must not be empty"},
		{"bad link", id, "t", "s", "see my repo", "shiplog: milestone link must start with https:// or http://"},
	}
	for _, tc := range cases {
		uassert.AbortsWithMessage(t, cur, tc.want, func() {
			AddMilestone(cross(cur), tc.projectID, tc.title, tc.summary, tc.link)
		}, tc.label)
	}
	uassert.Equal(t, 0, MilestoneCount(id), "rejected milestones must not be stored")
}

func TestAddReview(cur realm, t *testing.T) {
	testing.SetRealm(testing.NewUserRealm(alice))
	id := RegisterProject(cross(cur), "Reviewed Project", "A test project", repo, demo)
	mid := AddMilestone(cross(cur), id, "v1", "First", demo)
	_, _, reviewsBefore, endorsementsBefore := Stats()

	testing.SetHeight(300)
	testing.SetRealm(testing.NewUserRealm(bob))
	r1 := AddReview(cross(cur), id, 0, TagUX, "  Clear flow.\r\nSecond line.  ")
	r2 := AddReview(cross(cur), id, mid, TagEdgeCase, "Empty title is accepted")
	testing.SetRealm(testing.NewUserRealm(carol))
	r3 := AddReview(cross(cur), id, mid, TagComposability, "Expose a read-only getter")
	uassert.Equal(t, uint64(1), r1, "review IDs start at 1")
	uassert.Equal(t, uint64(2), r2)
	uassert.Equal(t, uint64(3), r3)

	r, ok := GetReview(id, r1)
	urequire.True(t, ok)
	uassert.Equal(t, r1, r.ID)
	uassert.Equal(t, id, r.ProjectID)
	uassert.Equal(t, uint64(0), r.MilestoneID)
	uassert.Equal(t, bob, r.Reviewer)
	uassert.Equal(t, TagUX, r.Tag)
	uassert.Equal(t, "Clear flow.\nSecond line.", r.Comment, "comment is trimmed and uses LF line endings")
	uassert.Equal(t, int64(300), r.Height)
	uassert.False(t, r.IsEndorsement())

	r, _ = GetReview(id, r2)
	uassert.Equal(t, mid, r.MilestoneID)
	uassert.Equal(t, TagEdgeCase, r.Tag)

	// Plain reviews count as reviews, not as endorsements.
	p, _ := GetProject(id)
	uassert.Equal(t, 3, p.ReviewCount)
	uassert.Equal(t, 3, ReviewCount(id))
	uassert.Equal(t, 0, p.EndorsementCount)
	m, _ := GetMilestone(id, mid)
	uassert.Equal(t, 2, m.ReviewCount)
	uassert.Equal(t, 0, m.EndorsementCount)

	_, _, reviewsAfter, endorsementsAfter := Stats()
	uassert.Equal(t, reviewsBefore+3, reviewsAfter)
	uassert.Equal(t, endorsementsBefore, endorsementsAfter)

	// The owner may comment on their own project.
	testing.SetRealm(testing.NewUserRealm(alice))
	uassert.Equal(t, uint64(4), AddReview(cross(cur), id, 0, TagUX, "Thanks, fixed in v2"))

	_, ok = GetReview(id, 99)
	uassert.False(t, ok)
	_, ok = GetReview(999999, 1)
	uassert.False(t, ok)
}

func TestAddReviewTagAliases(cur realm, t *testing.T) {
	testing.SetRealm(testing.NewUserRealm(alice))
	id := RegisterProject(cross(cur), "Tagged Project", "A test project", repo, demo)
	testing.SetRealm(testing.NewUserRealm(bob))

	cases := []struct{ in, want string }{
		{"EDGE_CASE", TagEdgeCase},
		{"EdgeCase", TagEdgeCase},
		{"edge-case", TagEdgeCase},
		{" edge case ", TagEdgeCase},
		{"ux", TagUX},
		{"Composability", TagComposability},
		{"endorse", TagEndorse},
	}
	for _, tc := range cases {
		rid := AddReview(cross(cur), id, 0, tc.in, "Comment for "+tc.in)
		r, _ := GetReview(id, rid)
		uassert.Equal(t, tc.want, r.Tag, tc.in)
	}
}

func TestAddReviewRejectsBadInput(cur realm, t *testing.T) {
	testing.SetRealm(testing.NewUserRealm(alice))
	id := RegisterProject(cross(cur), "Picky Project", "A test project", repo, demo)
	AddMilestone(cross(cur), id, "v1", "First", demo)
	testing.SetRealm(testing.NewUserRealm(bob))

	cases := []struct {
		label                  string
		projectID, milestoneID uint64
		tag, comment           string
		want                   string
	}{
		{"unknown project", 999999, 0, TagUX, "c", "shiplog: project 999999 not found"},
		{"unknown milestone", id, 2, TagUX, "c", "shiplog: milestone 2 not found in project " + utoa(id)},
		{"unknown tag", id, 0, "PRAISE", "c", "shiplog: unknown tag, use one of EDGE_CASE, UX, COMPOSABILITY, ENDORSE"},
		{"empty tag", id, 0, "", "c", "shiplog: unknown tag, use one of EDGE_CASE, UX, COMPOSABILITY, ENDORSE"},
		{"empty comment", id, 0, TagUX, "", "shiplog: comment must not be empty"},
		{"blank comment", id, 1, TagEndorse, " \n ", "shiplog: comment must not be empty"},
		{"long comment", id, 0, TagUX, strings.Repeat("a", 1001), "shiplog: comment is longer than 1000 characters"},
		{"control character", id, 0, TagUX, "bell\x07", "shiplog: comment must not contain control characters"},
		{"invalid UTF-8", id, 0, TagUX, "bad\xff", "shiplog: comment must be valid UTF-8"},
	}
	for _, tc := range cases {
		uassert.AbortsWithMessage(t, cur, tc.want, func() {
			AddReview(cross(cur), tc.projectID, tc.milestoneID, tc.tag, tc.comment)
		}, tc.label)
	}

	p, _ := GetProject(id)
	uassert.Equal(t, 0, p.ReviewCount, "rejected reviews must not be stored")
	uassert.Equal(t, 0, p.EndorsementCount)
	uassert.False(t, HasEndorsed(id, 1, bob), "a rejected endorsement must not be recorded")
}

func TestEndorsements(cur realm, t *testing.T) {
	testing.SetRealm(testing.NewUserRealm(alice))
	id := RegisterProject(cross(cur), "Endorsed Project", "A test project", repo, demo)
	m1 := AddMilestone(cross(cur), id, "v1", "First", demo)
	m2 := AddMilestone(cross(cur), id, "v2", "Second", demo)
	AddMaintainer(cross(cur), id, dave)
	_, _, _, totalBefore := Stats()

	uassert.False(t, HasEndorsed(id, 0, bob))

	// One address can endorse the project and each milestone once.
	testing.SetRealm(testing.NewUserRealm(bob))
	rid := AddReview(cross(cur), id, 0, TagEndorse, "Solid project")
	Endorse(cross(cur), id, m1, "v1 works as described")
	Endorse(cross(cur), id, m2, "v2 too")

	r, _ := GetReview(id, rid)
	uassert.True(t, r.IsEndorsement())
	uassert.True(t, HasEndorsed(id, 0, bob))
	uassert.True(t, HasEndorsed(id, m1, bob))
	uassert.False(t, HasEndorsed(id, m1, carol))

	uassert.AbortsWithMessage(t, cur, "shiplog: you have already endorsed this project", func() {
		Endorse(cross(cur), id, 0, "Again")
	})
	uassert.AbortsWithMessage(t, cur, "shiplog: you have already endorsed this milestone", func() {
		AddReview(cross(cur), id, m1, "endorse", "Again")
	})

	// Someone else can endorse the same targets.
	testing.SetRealm(testing.NewUserRealm(carol))
	Endorse(cross(cur), id, 0, "Agreed")
	Endorse(cross(cur), id, m1, "Agreed")

	// Endorsing does not block other feedback from the same address.
	AddReview(cross(cur), id, m1, TagUX, "The form could prefill the ID")

	// The owner and maintainers cannot endorse their own project.
	self := "shiplog: the owner and maintainers cannot endorse their own project"
	testing.SetRealm(testing.NewUserRealm(alice))
	uassert.AbortsWithMessage(t, cur, self, func() { Endorse(cross(cur), id, 0, "I like my project") })
	testing.SetRealm(testing.NewUserRealm(dave))
	uassert.AbortsWithMessage(t, cur, self, func() { Endorse(cross(cur), id, m2, "We did great") })

	p, _ := GetProject(id)
	uassert.Equal(t, 5, p.EndorsementCount, "project and milestone endorsements both count")
	uassert.Equal(t, 5, EndorsementCount(id))
	uassert.Equal(t, 6, p.ReviewCount, "endorsements are reviews too")

	first, _ := GetMilestone(id, m1)
	uassert.Equal(t, 2, first.EndorsementCount)
	uassert.Equal(t, 3, first.ReviewCount)
	second, _ := GetMilestone(id, m2)
	uassert.Equal(t, 1, second.EndorsementCount)

	_, _, _, totalAfter := Stats()
	uassert.Equal(t, totalBefore+5, totalAfter)
}

func TestListFunctions(cur realm, t *testing.T) {
	owner := testutils.TestAddress("lister")
	testing.SetRealm(testing.NewUserRealm(owner))
	first := RegisterProject(cross(cur), "List One", "A test project", repo, demo)
	testing.SetRealm(testing.NewUserRealm(owner))
	second := RegisterProject(cross(cur), "List Two", "A test project", repo, demo)
	for i := 1; i <= 7; i++ {
		AddMilestone(cross(cur), first, "Milestone "+itoa(i), "Summary", demo)
	}
	testing.SetRealm(testing.NewUserRealm(bob))
	for i := 1; i <= 7; i++ {
		AddReview(cross(cur), first, 0, TagUX, "Review "+itoa(i))
	}

	// Newest first, with offset and limit.
	ms := ListMilestones(first, 0, 3)
	urequire.Equal(t, 3, len(ms))
	uassert.Equal(t, uint64(7), ms[0].ID)
	uassert.Equal(t, uint64(5), ms[2].ID)
	ms = ListMilestones(first, 5, 3)
	urequire.Equal(t, 2, len(ms), "the last page is short")
	uassert.Equal(t, uint64(2), ms[0].ID)
	uassert.Equal(t, uint64(1), ms[1].ID)
	uassert.Equal(t, 0, len(ListMilestones(first, 7, 3)), "an offset past the end is empty")
	uassert.Equal(t, 7, len(ListMilestones(first, -1, 0)), "a non-positive limit means the maximum")
	uassert.Equal(t, 0, len(ListMilestones(999999, 0, 10)))

	rs := ListReviews(first, 1, 2)
	urequire.Equal(t, 2, len(rs))
	uassert.Equal(t, uint64(6), rs[0].ID)
	uassert.Equal(t, "Review 5", rs[1].Comment)
	uassert.Equal(t, 0, len(ListReviews(999999, 0, 10)))

	ps := ListProjects(0, 2)
	urequire.Equal(t, 2, len(ps))
	uassert.Equal(t, second, ps[0].ID, "newest project first")
	uassert.Equal(t, first, ps[1].ID)
	uassert.Equal(t, ProjectCount(), len(ListProjects(0, 0)))

	owned := ListProjectsByOwner(owner, 0, 10)
	urequire.Equal(t, 2, len(owned))
	uassert.Equal(t, first, owned[0].ID, "oldest first")
	uassert.Equal(t, second, owned[1].ID)
	owned = ListProjectsByOwner(owner, 1, 10)
	urequire.Equal(t, 1, len(owned))
	uassert.Equal(t, second, owned[0].ID)
	uassert.Equal(t, 1, len(ListProjectsByOwner(owner, 0, 1)))
	uassert.Equal(t, 0, len(ListProjectsByOwner(testutils.TestAddress("nobody"), 0, 10)))
	uassert.Equal(t, 0, len(ListProjectsByOwner(address("garbage"), 0, 10)))
}

func TestListLimitIsCapped(cur realm, t *testing.T) {
	testing.SetRealm(testing.NewUserRealm(alice))
	id := RegisterProject(cross(cur), "Busy Project", "A test project", repo, demo)
	for i := 0; i < MaxPageSize+5; i++ {
		AddMilestone(cross(cur), id, "Milestone", "Summary", demo)
	}
	uassert.Equal(t, MaxPageSize, len(ListMilestones(id, 0, 1000)))
	uassert.Equal(t, 5, len(ListMilestones(id, MaxPageSize, 1000)))
}

// A realm can own a project: the owner is the calling realm, not the user
// who signed the transaction.
func TestRealmCaller(cur realm, t *testing.T) {
	const botPath = "gno.land/r/test/shipbot"
	bot := testing.NewCodeRealm(botPath)

	testing.SetRealm(bot)
	id := RegisterProject(cross(cur), "Bot Project", "Owned by a realm", repo, demo)
	AddMilestone(cross(cur), id, "Automated ship", "Logged by the realm itself", demo)

	p, _ := GetProject(id)
	uassert.Equal(t, bot.Address(), p.Owner)
	uassert.True(t, CanShip(id, bot.Address()))

	testing.SetRealm(testing.NewUserRealm(alice))
	uassert.AbortsWithMessage(t, cur, "shiplog: only the project owner or a maintainer can add a milestone", func() {
		AddMilestone(cross(cur), id, "Not the bot", "Rejected", demo)
	})
}

// Read functions hand out copies: changing one must not change realm state.
func TestSnapshotsAreCopies(cur realm, t *testing.T) {
	testing.SetRealm(testing.NewUserRealm(alice))
	id := RegisterProject(cross(cur), "Immutable Project", "A test project", repo, demo)
	mid := AddMilestone(cross(cur), id, "v1", "First", demo)
	testing.SetRealm(testing.NewUserRealm(bob))
	rid := AddReview(cross(cur), id, mid, TagUX, "Original comment")

	p, _ := GetProject(id)
	p.Name = "Tampered"
	p.Owner = bob
	p.EndorsementCount = 1000
	m, _ := GetMilestone(id, mid)
	m.Title = "Tampered"
	r, _ := GetReview(id, rid)
	r.Comment = "Tampered"
	listed := ListMilestones(id, 0, 1)
	listed[0].Title = "Tampered"

	p, _ = GetProject(id)
	uassert.Equal(t, "Immutable Project", p.Name)
	uassert.Equal(t, alice, p.Owner)
	uassert.Equal(t, 0, p.EndorsementCount)
	m, _ = GetMilestone(id, mid)
	uassert.Equal(t, "v1", m.Title)
	r, _ = GetReview(id, rid)
	uassert.Equal(t, "Original comment", r.Comment)
}

func TestRecentShipsIsBounded(cur realm, t *testing.T) {
	testing.SetRealm(testing.NewUserRealm(alice))
	id := RegisterProject(cross(cur), "Prolific Project", "A test project", repo, demo)
	for i := 1; i <= recentShipsMax+3; i++ {
		AddMilestone(cross(cur), id, "Ship "+itoa(i), "Summary", demo)
	}

	urequire.Equal(t, recentShipsMax, len(recentShips))
	newest := recentShips[len(recentShips)-1]
	uassert.Equal(t, id, newest.projectID)
	uassert.Equal(t, uint64(recentShipsMax+3), newest.milestoneID)
	oldest := recentShips[0]
	uassert.Equal(t, uint64(4), oldest.milestoneID, "the oldest entries are dropped")
}
