// PKGPATH: gno.land/r/test/main

// The register -> ship -> review loop, seen from another package, with the
// pages gnoweb would show at each step.
package main

import (
	"testing"

	"gno.land/p/nt/testutils/v0"
	"gno.land/r/shiplog/shiplog"
)

func main(cur realm) {
	alice := testutils.TestAddress("alice")
	bob := testutils.TestAddress("bob")
	carol := testutils.TestAddress("carol")

	println("===== home, empty =====")
	println(shiplog.Render(""))

	// Alice registers a project and ships twice.
	testing.SetRealm(testing.NewUserRealm(alice))
	id := shiplog.RegisterProject(cross(cur),
		"Tally",
		"On-chain polls with one vote per address",
		"https://github.com/alice/tally",
		"https://onyx.testnets.gno.land/r/alice/tally",
	)
	shiplog.AddMilestone(cross(cur), id,
		"Testnet deploy",
		"Realm deployed, polls can be created and closed",
		"https://onyx.testnets.gno.land/r/alice/tally",
	)
	m2 := shiplog.AddMilestone(cross(cur), id,
		"Vote receipts",
		"Each vote now emits an event that indexers can follow",
		"https://github.com/alice/tally/pull/7",
	)

	// Bob reviews the project and the second milestone.
	testing.SetRealm(testing.NewUserRealm(bob))
	shiplog.AddReview(cross(cur), id, 0, shiplog.TagUX,
		"The poll page shows the options but not who created the poll.")
	shiplog.AddReview(cross(cur), id, m2, "EdgeCase",
		"Closing a poll twice panics with an index error.\nReturn a clear message instead.")

	// Carol endorses the project and the second milestone.
	testing.SetRealm(testing.NewUserRealm(carol))
	shiplog.Endorse(cross(cur), id, 0, "Used it for our team vote, worked first time.")
	shiplog.Endorse(cross(cur), id, m2, "Receipts make this easy to index.")

	p, _ := shiplog.GetProject(id)
	println("===== counts =====")
	println("milestones:", shiplog.MilestoneCount(id))
	println("reviews:", p.ReviewCount)
	println("endorsements:", shiplog.EndorsementCount(id))
	println("carol endorsed project:", shiplog.HasEndorsed(id, 0, carol))
	println("bob endorsed project:", shiplog.HasEndorsed(id, 0, bob))

	println("===== home =====")
	println(shiplog.Render(""))
	println("===== project/1 =====")
	println(shiplog.Render("project/1"))
	println("===== builder =====")
	println(shiplog.Render("builder/" + alice.String()))
}

// Output:
// ===== home, empty =====
// # ShipLog
//
// Ship in public and get reviewed on-chain. Builders register a project, log each milestone with a link that proves it, and collect tagged reviews and endorsements from their peers. Everything on this page is realm state.
//
// 0 projects · 0 milestones · 0 reviews · 0 endorsements
//
// [Register a project](/r/shiplog/shiplog$help&func=RegisterProject)
//
// ## Projects
//
// No projects yet. [Register the first one](/r/shiplog/shiplog$help&func=RegisterProject).
//
// ## How it works
//
// 1. **Register** a project with `RegisterProject`: a name, a one-line summary, a repo URL and a demo URL.
// 2. **Ship** with `AddMilestone` each time you deliver something, and attach a link that proves it.
// 3. **Review** any project with `AddReview`, tagged `EDGE_CASE`, `UX`, `COMPOSABILITY`, `ENDORSE`.
//
// Other realms can call the same functions, and read a project with `GetProject`, `MilestoneCount` or `EndorsementCount`.
//
// ===== counts =====
// milestones: 2
// reviews: 4
// endorsements: 2
// carol endorsed project: true
// bob endorsed project: false
// ===== home =====
// # ShipLog
//
// Ship in public and get reviewed on-chain. Builders register a project, log each milestone with a link that proves it, and collect tagged reviews and endorsements from their peers. Everything on this page is realm state.
//
// 1 project · 2 milestones · 4 reviews · 2 endorsements
//
// [Register a project](/r/shiplog/shiplog$help&func=RegisterProject)
//
// ## Latest ships
//
// - **Vote receipts** in [Tally](/r/shiplog/shiplog:project/1) · 2009-02-13 23:31 UTC
// - **Testnet deploy** in [Tally](/r/shiplog/shiplog:project/1) · 2009-02-13 23:31 UTC
//
// ## Projects
//
// | # | Project | Owner | Milestones | Reviews | Endorsements | Last ship |
// | --- | --- | --- | --- | --- | --- | --- |
// | 1 | [Tally](/r/shiplog/shiplog:project/1) | [g1v9kxjc…40gh](/r/shiplog/shiplog:builder/g1v9kxjcm9ta047h6lta047h6lta047h6lzd40gh) | 2 | 4 | 2 | 2009-02-13 |
//
// ## How it works
//
// 1. **Register** a project with `RegisterProject`: a name, a one-line summary, a repo URL and a demo URL.
// 2. **Ship** with `AddMilestone` each time you deliver something, and attach a link that proves it.
// 3. **Review** any project with `AddReview`, tagged `EDGE_CASE`, `UX`, `COMPOSABILITY`, `ENDORSE`.
//
// Other realms can call the same functions, and read a project with `GetProject`, `MilestoneCount` or `EndorsementCount`.
//
// ===== project/1 =====
// # Tally
//
// On\-chain polls with one vote per address
//
// - **Project ID:** 1
// - **Owner:** [g1v9kxjc…40gh](/r/shiplog/shiplog:builder/g1v9kxjcm9ta047h6lta047h6lta047h6lzd40gh)
// - **Repo:** [github\.com/alice/tally](https://github.com/alice/tally)
// - **Demo:** [onyx\.testnets\.gno\.land/r/alice/tally](https://onyx.testnets.gno.land/r/alice/tally)
// - **Registered:** 2009-02-13 23:31 UTC at block 123
// - **Activity:** 2 milestones · 4 reviews · 2 endorsements
//
// [Add a milestone](/r/shiplog/shiplog$help&func=AddMilestone&projectID=1) · [Review this project](/r/shiplog/shiplog$help&func=AddReview&projectID=1&milestoneID=0) · [Endorse this project](/r/shiplog/shiplog$help&func=Endorse&projectID=1&milestoneID=0)
//
// ## Milestones
//
// ### #2 Vote receipts
//
// Each vote now emits an event that indexers can follow
//
// - **Proof:** [github\.com/alice/tally/pull/7](https://github.com/alice/tally/pull/7)
// - **Shipped:** 2009-02-13 23:31 UTC at block 123 by [g1v9kxjc…40gh](/r/shiplog/shiplog:builder/g1v9kxjcm9ta047h6lta047h6lta047h6lzd40gh)
// - **Feedback:** 2 reviews · 1 endorsement
//
// [Review this milestone](/r/shiplog/shiplog$help&func=AddReview&projectID=1&milestoneID=2) · [Endorse this milestone](/r/shiplog/shiplog$help&func=Endorse&projectID=1&milestoneID=2)
//
// ### #1 Testnet deploy
//
// Realm deployed, polls can be created and closed
//
// - **Proof:** [onyx\.testnets\.gno\.land/r/alice/tally](https://onyx.testnets.gno.land/r/alice/tally)
// - **Shipped:** 2009-02-13 23:31 UTC at block 123 by [g1v9kxjc…40gh](/r/shiplog/shiplog:builder/g1v9kxjcm9ta047h6lta047h6lta047h6lzd40gh)
// - **Feedback:** 0 reviews · 0 endorsements
//
// [Review this milestone](/r/shiplog/shiplog$help&func=AddReview&projectID=1&milestoneID=1) · [Endorse this milestone](/r/shiplog/shiplog$help&func=Endorse&projectID=1&milestoneID=1)
//
// ## Reviews
//
// **Endorsement** on milestone #2 · [g1vdshym…sz94](/r/shiplog/shiplog:builder/g1vdshymmvta047h6lta047h6lta047h6l2asz94) · 2009-02-13 23:31 UTC
//
// > Receipts make this easy to index\.
//
// **Endorsement** on the project · [g1vdshym…sz94](/r/shiplog/shiplog:builder/g1vdshymmvta047h6lta047h6lta047h6l2asz94) · 2009-02-13 23:31 UTC
//
// > Used it for our team vote, worked first time\.
//
// **Edge case** on milestone #2 · [g1vfhkyh…vdhu](/r/shiplog/shiplog:builder/g1vfhkyh6lta047h6lta047h6lta047h6l03vdhu) · 2009-02-13 23:31 UTC
//
// > Closing a poll twice panics with an index error\.\
// > Return a clear message instead\.
//
// **UX** on the project · [g1vfhkyh…vdhu](/r/shiplog/shiplog:builder/g1vfhkyh6lta047h6lta047h6lta047h6l03vdhu) · 2009-02-13 23:31 UTC
//
// > The poll page shows the options but not who created the poll\.
//
// [← All projects](/r/shiplog/shiplog)
//
// ===== builder =====
// # Builder g1v9kxjcm9ta047h6lta047h6lta047h6lzd40gh
//
// | # | Project | Milestones | Reviews | Endorsements | Last ship |
// | --- | --- | --- | --- | --- | --- |
// | 1 | [Tally](/r/shiplog/shiplog:project/1) | 2 | 4 | 2 | 2009-02-13 |
//
// [← All projects](/r/shiplog/shiplog)
