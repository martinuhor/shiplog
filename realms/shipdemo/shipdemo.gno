// Package shipdemo is a small example of a realm that builds on ShipLog.
//
// It registers itself as a ShipLog project, so the project is owned by this
// realm's address and not by a person. Each call to Release then records a
// milestone from realm code, and the realm reads its own review counts back
// from ShipLog.
//
// The three patterns shown here are the ones any integrating realm needs:
//
//	shiplog.RegisterProject(cross(cur), ...)   // own a project as a realm
//	shiplog.AddMilestone(cross(cur), id, ...)  // ship from code
//	shiplog.EndorsementCount(id)               // read reputation
package shipdemo

import (
	"chain/runtime"
	"strconv"
	"strings"

	"gno.land/p/nt/markdown/sanitize/v0"
	"gno.land/r/shiplog/shiplog"
)

var (
	admin     address // the account that deployed this realm
	projectID uint64  // this realm's project on ShipLog, 0 until Start is called
	realmLink string  // gnoweb path of this realm
)

func init(cur realm) {
	admin = cur.Previous().Address()
	realmLink = strings.TrimPrefix(cur.PkgPath(), runtime.ChainDomain())
}

// Start registers this realm as a project on ShipLog and returns the project
// ID. Only the admin can call it, and only once. ShipLog validates the fields
// and rejects a name that is already taken.
func Start(cur realm, name, summary, repoURL, demoURL string) uint64 {
	assertAdmin(cur.Previous().Address())
	if projectID != 0 {
		panic("shipdemo: already started as project " + strconv.FormatUint(projectID, 10))
	}
	// ShipLog sees this realm as the caller, so this realm owns the project.
	projectID = shiplog.RegisterProject(cross(cur), name, summary, repoURL, demoURL)
	return projectID
}

// Release records a new version as a milestone on ShipLog and returns the
// milestone ID. Only the admin can call it.
func Release(cur realm, version, notes, link string) uint64 {
	assertAdmin(cur.Previous().Address())
	assertStarted()
	return shiplog.AddMilestone(cross(cur), projectID, "Release "+version, notes, link)
}

// Admin returns the account that controls this realm.
func Admin() address {
	return admin
}

// ProjectID returns this realm's project ID on ShipLog, or 0 before Start.
func ProjectID() uint64 {
	return projectID
}

// Endorsements returns how many endorsements this realm's project has
// received on ShipLog.
func Endorsements() int {
	return shiplog.EndorsementCount(projectID)
}

// IsEndorsed reports whether the project has at least min endorsements. A
// realm can gate a feature on a check like this one.
func IsEndorsed(min int) bool {
	return projectID != 0 && shiplog.EndorsementCount(projectID) >= min
}

// Render shows what ShipLog knows about this realm.
func Render(_ string) string {
	var b strings.Builder
	b.WriteString("# ShipLog integration demo\n\n")
	b.WriteString("This realm owns a project on ShipLog and ships milestones from its own code.\n\n")

	p, ok := shiplog.GetProject(projectID)
	if !ok {
		b.WriteString("Not started yet. The admin can [call Start](" + realmLink + "$help&func=Start) to register it.\n")
		return b.String()
	}

	b.WriteString("- **Project:** [" + sanitize.InlineText(p.Name) + "](" + shiplog.ProjectPath(p.ID) + ")\n")
	b.WriteString("- **Releases:** " + strconv.Itoa(p.MilestoneCount) + "\n")
	b.WriteString("- **Reviews:** " + strconv.Itoa(p.ReviewCount) + "\n")
	b.WriteString("- **Endorsements:** " + strconv.Itoa(p.EndorsementCount) + "\n")
	if m, ok := shiplog.LatestMilestone(p.ID); ok {
		b.WriteString("- **Latest:** " + sanitize.InlineText(m.Title) + "\n")
	}
	b.WriteString("\n[Record a release](" + realmLink + "$help&func=Release)\n")
	return b.String()
}

func assertAdmin(caller address) {
	if caller != admin {
		panic("shipdemo: only the admin can do this")
	}
}

func assertStarted() {
	if projectID == 0 {
		panic("shipdemo: call Start first")
	}
}
