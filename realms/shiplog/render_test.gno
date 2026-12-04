package shiplog

import (
	"strings"
	"testing"

	"gno.land/p/nt/testutils/v0"
	"gno.land/p/nt/uassert/v0"
	"gno.land/p/nt/urequire/v0"
)

// assertContains fails the test if out lacks any of the wanted fragments.
func assertContains(t *testing.T, out string, wants ...string) {
	t.Helper()
	for _, want := range wants {
		if !strings.Contains(out, want) {
			t.Errorf("render output is missing %q\n--- output ---\n%s", want, out)
		}
	}
}

// assertNotContains fails the test if out has any of the unwanted fragments.
func assertNotContains(t *testing.T, out string, unwanted ...string) {
	t.Helper()
	for _, s := range unwanted {
		if strings.Contains(out, s) {
			t.Errorf("render output must not contain %q\n--- output ---\n%s", s, out)
		}
	}
}

func TestRenderHome(cur realm, t *testing.T) {
	testing.SetRealm(testing.NewUserRealm(alice))
	id := RegisterProject(cross(cur), "Home Page Project", "Shown on the home page", repo, demo)
	AddMilestone(cross(cur), id, "Home page ship", "Listed under latest ships", demo)
	idle := RegisterProject(cross(cur), "Idle Project", "Has not shipped", repo, demo)

	nProjects, nMilestones, nReviews, nEndorsements := Stats()
	out := Render("")
	assertContains(t, out,
		"# ShipLog\n",
		count(nProjects, "project")+" · "+count(nMilestones, "milestone")+" · "+
			count(nReviews, "review")+" · "+count(nEndorsements, "endorsement"),
		"[Register a project]("+realmLink+"$help&func=RegisterProject)",
		"## Latest ships\n",
		"- **Home page ship** in [Home Page Project]("+realmLink+":project/"+utoa(id)+")",
		"## Projects\n",
		"| "+utoa(id)+" | [Home Page Project]("+realmLink+":project/"+utoa(id)+") | "+addrLink(alice)+" | 1 | 0 | 0 | ",
		"| "+utoa(idle)+" | [Idle Project]("+realmLink+":project/"+utoa(idle)+") | "+addrLink(alice)+" | 0 | 0 | 0 | none yet |",
		"## How it works\n",
	)

	// A trailing slash and an empty query are still the home page.
	uassert.Equal(t, out, Render("/"))
	uassert.Equal(t, out, Render("?"))
}

func TestRenderProject(cur realm, t *testing.T) {
	testing.SetHeight(4242)
	testing.SetRealm(testing.NewUserRealm(alice))
	id := RegisterProject(cross(cur), "Rendered Project", "Shows every section", repo, demo)
	AddMaintainer(cross(cur), id, dave)
	mid := AddMilestone(cross(cur), id, "First ship", "It works", "https://example.com/proof?tx=1&v=2")
	testing.SetRealm(testing.NewUserRealm(bob))
	AddReview(cross(cur), id, 0, TagComposability, "Expose the vote count")
	Endorse(cross(cur), id, mid, "Verified on testnet")

	sid, smid := utoa(id), utoa(mid)
	out := Render("project/" + sid)
	assertContains(t, out,
		"# Rendered Project\n",
		"Shows every section\n",
		"- **Project ID:** "+sid+"\n",
		"- **Owner:** "+addrLink(alice)+"\n",
		"- **Maintainers:** "+addrLink(dave)+"\n",
		"- **Repo:** [github\\.com/example/project]("+repo+")\n",
		"- **Demo:** [example\\.com/demo]("+demo+")\n",
		" at block 4242\n",
		"- **Activity:** 1 milestone · 2 reviews · 1 endorsement\n",
		"[Add a milestone]("+realmLink+"$help&func=AddMilestone&projectID="+sid+")",
		"[Review this project]("+realmLink+"$help&func=AddReview&projectID="+sid+"&milestoneID=0)",
		"[Endorse this project]("+realmLink+"$help&func=Endorse&projectID="+sid+"&milestoneID=0)",
		"### #1 First ship\n",
		"(https://example.com/proof?tx=1&v=2)",
		" by "+addrLink(alice)+"\n",
		"- **Feedback:** 1 review · 1 endorsement\n",
		"[Review this milestone]("+realmLink+"$help&func=AddReview&projectID="+sid+"&milestoneID="+smid+")",
		"[Endorse this milestone]("+realmLink+"$help&func=Endorse&projectID="+sid+"&milestoneID="+smid+")",
		"**Composability** on the project · "+addrLink(bob),
		"> Expose the vote count\n",
		"**Endorsement** on milestone #1 · "+addrLink(bob),
		"> Verified on testnet\n",
		"[← All projects]("+realmLink+")",
	)
	assertNotContains(t, out, "Archived", "See all")

	// The newest review comes first.
	uassert.True(t, strings.Index(out, "Verified on testnet") < strings.Index(out, "Expose the vote count"),
		"reviews should be listed newest first")

	// Path variants resolve to the same page.
	uassert.Equal(t, out, Render("project/"+sid+"/"))
	uassert.Equal(t, out, Render("/project/"+sid))

	// The address in the owner link leads to the builder page.
	assertContains(t, out, "("+realmLink+":builder/"+alice.String()+")")
}

func TestRenderEmptyAndArchivedProject(cur realm, t *testing.T) {
	testing.SetRealm(testing.NewUserRealm(alice))
	id := RegisterProject(cross(cur), "Quiet Project", "Nothing here yet", repo, demo)
	sid := utoa(id)

	out := Render("project/" + sid)
	assertContains(t, out, "Nothing shipped yet.\n", "No reviews yet.\n", "[Add a milestone](")
	assertNotContains(t, out, "- **Maintainers:**")
	assertContains(t, Render("project/"+sid+"/milestones"), "Nothing shipped yet.\n")
	assertContains(t, Render("project/"+sid+"/reviews"), "No reviews yet.\n")

	AddMilestone(cross(cur), id, "Only ship", "Before archiving", demo)
	SetProjectActive(cross(cur), id, false)

	// An archived project shows a notice and offers no actions.
	out = Render("project/" + sid)
	assertContains(t, out, "**Archived.**", "### #1 Only ship\n")
	assertNotContains(t, out, "$help&func=")
	assertNotContains(t, Render("project/"+sid+"/milestones"), "$help&func=")
	assertContains(t, Render(""), "[Quiet Project]("+realmLink+":project/"+sid+") (archived) |")
}

// User text must show up as text: it cannot add headings, links, images,
// tables or HTML to a page.
func TestRenderEscapesUserText(cur realm, t *testing.T) {
	testing.SetRealm(testing.NewUserRealm(alice))
	id := RegisterProject(cross(cur), "Hostile Project",
		"**bold** [click](https://evil.example) ![img](https://evil.example/p.png) | cell <b>html</b> # heading",
		repo, demo)
	AddMilestone(cross(cur), id,
		"# Fake | [x](https://evil.example) `code`",
		"1. item <script>alert(1)</script> <gno-form>",
		demo)
	testing.SetRealm(testing.NewUserRealm(bob))
	AddReview(cross(cur), id, 1, TagUX, strings.Join([]string{
		"First line",
		"# Injected heading",
		"",
		"[link](javascript:alert(1)) and [phish](https://evil.example)",
		"![pixel](https://evil.example/t.gif)",
		"| a | b |",
		"> nested quote",
		"    indented code",
		"```",
		"<gno-columns>",
		"Setext",
		"===",
		"- item",
		"<script>alert(2)</script>",
		"\u200b",
		"last line",
	}, "\n"))

	sid := utoa(id)
	for _, path := range []string{"", "project/" + sid, "project/" + sid + "/milestones", "project/" + sid + "/reviews"} {
		out := Render(path)

		// No user-supplied link or image survives as markdown.
		assertNotContains(t, out, "](https://evil", "](javascript:", "![")
		// Every '<' and '`' typed by a user is escaped.
		stripped := strings.NewReplacer("\\<", "", "\\`", "").Replace(out)
		for _, line := range strings.Split(stripped, "\n") {
			if strings.Contains(line, "<") {
				t.Errorf("%q: unescaped '<' in line %q", path, line)
			}
			// The home page documents function names in backticks.
			if strings.Contains(line, "`") && !strings.Contains(line, "`RegisterProject`") &&
				!strings.Contains(line, "`AddMilestone`") && !strings.Contains(line, "`AddReview`") &&
				!strings.Contains(line, "`GetProject`") {
				t.Errorf("%q: unescaped '`' in line %q", path, line)
			}
		}
		// Injected text never starts a heading, a table row or a list.
		for _, line := range strings.Split(out, "\n") {
			for _, marker := range []string{"Injected", "Fake", "nested", "item", "Setext", "===", "indented"} {
				if !strings.Contains(line, marker) {
					continue
				}
				if strings.HasPrefix(line, "#") && !strings.HasPrefix(line, "### #1 \\# Fake") {
					t.Errorf("%q: user text became a heading: %q", path, line)
				}
				if strings.HasPrefix(line, "|") || strings.HasPrefix(line, "- item") || strings.HasPrefix(line, "===") {
					t.Errorf("%q: user text became block markup: %q", path, line)
				}
			}
		}
	}

	// The comment is one blockquote: every line of it starts with '>'.
	out := Render("project/" + sid)
	start := strings.Index(out, "> First line")
	end := strings.Index(out, "> last line")
	urequire.True(t, start >= 0 && end > start, "comment should be rendered as a quote")
	for _, line := range strings.Split(out[start:end], "\n") {
		if line != "" && !strings.HasPrefix(line, ">") {
			t.Errorf("comment line escaped the blockquote: %q", line)
		}
	}
	assertContains(t, out,
		"> First line\\\n> \\# Injected heading\n>\n",
		"> \\===\\\n",               // not a setext underline
		"> indented code\\\n",       // not an indented code block
		"> \\<gno\\-columns\\>\\\n", // not a gnoweb extension tag
		"### #1 \\# Fake | \\[x\\]\\(https://evil\\.example\\) \\`code\\`\n",
	)
}

func TestQuote(t *testing.T) {
	cases := []struct{ in, want string }{
		{"one line", "> one line\n"},
		{"two\nlines", "> two\\\n> lines\n"},
		{"para one\n\npara two", "> para one\n>\n> para two\n"},
		{"  padded  \n\tindented", "> padded\\\n> indented\n"},
		{"title\n===", "> title\\\n> \\===\n"},
		{"a\n\u200b\nb", "> a\n>\n> b\n"},
		{"ends with backslash\\", "> ends with backslash\\\\\n"},
	}
	for _, tc := range cases {
		uassert.Equal(t, tc.want, quote(tc.in), tc.in)
	}
}

func TestRenderNotFound(cur realm, t *testing.T) {
	testing.SetRealm(testing.NewUserRealm(alice))
	id := RegisterProject(cross(cur), "Findable Project", "Exists", repo, demo)
	sid := utoa(id)

	notFound := renderNotFound()
	assertContains(t, notFound, "# Page not found", "[Back to ShipLog]("+realmLink+")")

	paths := []string{
		"nope",
		"project",
		"project/",
		"project/0",
		"project/999999",
		"project/abc",
		"project/-1",
		"project/" + sid + "/unknown",
		"project/" + sid + "/milestones/extra",
		"builder",
		"builder/not-an-address",
		"builder/" + alice.String() + "/extra",
		"<script>alert(1)</script>",
		"project/[x](https://evil.example)",
		"builder/# heading",
	}
	for _, path := range paths {
		uassert.Equal(t, notFound, Render(path), path)
	}
}

func TestRenderBuilder(cur realm, t *testing.T) {
	builder := testutils.TestAddress("builderpage")
	testing.SetRealm(testing.NewUserRealm(builder))
	first := RegisterProject(cross(cur), "Builder One", "First", repo, demo)
	second := RegisterProject(cross(cur), "Builder Two", "Second", repo, demo)
	AddMilestone(cross(cur), second, "Ship", "Shipped", demo)

	out := Render("builder/" + builder.String())
	assertContains(t, out,
		"# Builder "+builder.String()+"\n",
		"| "+utoa(first)+" | [Builder One]("+realmLink+":project/"+utoa(first)+") | 0 | 0 | 0 | none yet |",
		"| "+utoa(second)+" | [Builder Two]("+realmLink+":project/"+utoa(second)+") | 1 | 0 | 0 | ",
		"[← All projects]("+realmLink+")",
	)
	assertNotContains(t, out, "Home Page Project", "Showing the first")

	out = Render("builder/" + testutils.TestAddress("nobody-here").String())
	assertContains(t, out, "This address owns no projects.")
}

func TestRenderPagination(cur realm, t *testing.T) {
	testing.SetRealm(testing.NewUserRealm(alice))
	id := RegisterProject(cross(cur), "Paged Project", "Many records", repo, demo)
	for i := 1; i <= 12; i++ {
		AddMilestone(cross(cur), id, "Ship number "+itoa(i)+".", "Summary", demo)
	}
	testing.SetRealm(testing.NewUserRealm(bob))
	for i := 1; i <= 23; i++ {
		AddReview(cross(cur), id, 0, TagUX, "Review number "+itoa(i)+".")
	}
	sid := utoa(id)
	base := realmLink + ":project/" + sid

	// The project page previews the newest records and links to the rest.
	out := Render("project/" + sid)
	assertContains(t, out,
		"### #12 Ship number 12\\.\n", "### #8 Ship number 8\\.\n",
		"[See all 12 milestones]("+base+"/milestones)",
		"> Review number 23\\.\n", "> Review number 19\\.\n",
		"[See all 23 reviews]("+base+"/reviews)",
	)
	assertNotContains(t, out, "### #7 ", "> Review number 18\\.")

	// Milestones: 12 records on 2 pages.
	out = Render("project/" + sid + "/milestones")
	assertContains(t, out, "# Paged Project: milestones\n", "### #12 ", "### #3 ",
		"Page 1 of 2 · [Older →]("+base+"/milestones?page=2)",
		"[← Back to the project]("+base+")")
	assertNotContains(t, out, "### #2 ", "Newer")
	out = Render("project/" + sid + "/milestones?page=2")
	assertContains(t, out, "### #2 ", "### #1 ", "[← Newer]("+base+"/milestones?page=1) · Page 2 of 2\n")
	assertNotContains(t, out, "### #3 ", "Older")

	// Reviews: 23 records on 3 pages.
	out = Render("project/" + sid + "/reviews?page=2")
	assertContains(t, out, "> Review number 13\\.\n", "> Review number 4\\.\n",
		"[← Newer]("+base+"/reviews?page=1) · Page 2 of 3 · [Older →]("+base+"/reviews?page=3)")
	assertNotContains(t, out, "> Review number 14\\.", "> Review number 3\\.")
	out = Render("project/" + sid + "/reviews?page=3")
	assertContains(t, out, "> Review number 3\\.\n", "> Review number 1\\.\n", "Page 3 of 3\n")

	// Out-of-range and malformed page numbers fall back to a valid page.
	uassert.Equal(t, out, Render("project/"+sid+"/reviews?page=99"), "page past the end shows the last page")
	first := Render("project/" + sid + "/reviews")
	for _, q := range []string{"?page=0", "?page=-3", "?page=abc", "?page=", "?other=1", "?page=1&page=2", "?%zz"} {
		uassert.Equal(t, first, Render("project/"+sid+"/reviews"+q), q)
	}
}

func TestRenderHomePagination(cur realm, t *testing.T) {
	testing.SetRealm(testing.NewUserRealm(alice))
	for i := 1; i <= listPageSize+1; i++ {
		RegisterProject(cross(cur), "Filler "+itoa(i), "Fills the home page", repo, demo)
	}
	total := ProjectCount()
	pages := (total + listPageSize - 1) / listPageSize
	urequire.True(t, pages >= 2)

	// Page 1 holds the newest projects and the feed.
	out := Render("")
	assertContains(t, out, "[Filler "+itoa(listPageSize+1)+"](",
		"Page 1 of "+itoa(pages)+" · [Older →]("+realmLink+"?page=2)")
	uassert.Equal(t, listPageSize, strings.Count(out, "\n| ")-2, "rows on a full page, header lines excluded")

	// The last page holds the oldest project and no feed.
	out = Render("?page=" + itoa(pages))
	assertContains(t, out, "| 1 | [", "[← Newer]("+realmLink+"?page="+itoa(pages-1)+") · Page "+itoa(pages)+" of "+itoa(pages)+"\n")
	assertNotContains(t, out, "## Latest ships", "Older")
}

func TestPaginate(t *testing.T) {
	cases := []struct {
		total, size, page             int
		wantOffset, wantPage, wantMax int
	}{
		{0, 10, 1, 0, 1, 1},
		{0, 10, 5, 0, 1, 1},
		{1, 10, 1, 0, 1, 1},
		{10, 10, 1, 0, 1, 1},
		{10, 10, 2, 0, 1, 1},
		{11, 10, 2, 10, 2, 2},
		{25, 10, 3, 20, 3, 3},
		{25, 10, 0, 0, 1, 3},
		{25, 10, -1, 0, 1, 3},
		{25, 10, 9, 20, 3, 3},
	}
	for _, tc := range cases {
		offset, page, pages := paginate(tc.total, tc.size, tc.page)
		uassert.Equal(t, tc.wantOffset, offset)
		uassert.Equal(t, tc.wantPage, page)
		uassert.Equal(t, tc.wantMax, pages)
	}
}
