#!/usr/bin/env python3
"""Writes the blog from blog/*.md: site/blog/index.html, one page per post, and the blog part of site/sitemap.xml.

    scripts/make-blog.py

A post is a Markdown file in blog/ that starts with these lines (the file name becomes the address):

    ---
    title: The title
    description: One or two sentences for the blog page and for search engines.
    date: 2026-12-17
    scene: night            (the landscape behind the cover: night, meadow, mountains)
    character: server       (who stands in it: server, detective, dig, sit, bite. Two are fine: server, detective)
    draft: yes              (optional: the post is left out until this line is gone)
    ---

The text understands: ## and ### headings, paragraphs, lists that start with "- ", quotes that start with "> ",
**bold**, *slanted*, `code`, [links](address), and a block of steps:

    ```steps
    The question | The answer
    ```

Nothing else is needed: no library, so the website run needs nothing new.
"""
import datetime
import html
import json
import math
import pathlib
import re

ROOT = pathlib.Path(__file__).resolve().parent.parent
POSTS, OUT, SITEMAP = ROOT / "blog", ROOT / "site/blog", ROOT / "site/sitemap.xml"
URL = "https://ruzzhound.com"
SCENES = {"night": (2000, 1125), "meadow": (2000, 1125), "mountains": (2000, 1125)}
CHARACTERS = {"server": (700, 690), "detective": (900, 720), "dig": (900, 622), "sit": (800, 1123), "bite": (900, 900)}
# Visits and Download clicks are counted with Umami, as on the home page (analytics.leslyg.com, our own; see privacy.html).
UMAMI = "https://analytics.leslyg.com"
CSP = ("default-src 'none'; img-src 'self'; style-src 'self'; font-src 'self'; "
       f"script-src 'self' {UMAMI}; connect-src {UMAMI}; base-uri 'none'; form-action 'none'")
# A post can play its audio from Voice (voice.leslyg.com, Lesly's own server): the player and its audio come from there.
VOICE = "https://voice.leslyg.com"
POST_CSP = CSP.replace(f"script-src 'self' {UMAMI}; connect-src {UMAMI};",
                       f"script-src 'self' {UMAMI} {VOICE}; connect-src {UMAMI} {VOICE}; media-src {VOICE};")
assert POST_CSP != CSP
DOWNLOAD = "https://github.com/lesly/ruzzhound/releases/latest/download/Ruzzhound.dmg"


def inline(text):
    prose = re.sub(r"`[^`]*`", "", text)
    if "![" in prose or re.search(r"<[A-Za-z/!]", prose):
        raise SystemExit(f"no pictures or HTML in a post: {text}")
    # Escaped once, here: a link's address is then already safe, apart from quotes.
    text = html.escape(text, quote=False)
    text = re.sub(r"\[([^\]]+)\]\(([^)\s]+)\)", lambda m: f'<a href="{m[2].replace(chr(34), "&quot;")}">{m[1]}</a>', text)
    text = re.sub(r"\*\*(.+?)\*\*", r"<strong>\1</strong>", text)
    text = re.sub(r"(?<![\w*])\*(?!\s)(.+?)(?<!\s)\*(?![\w*])", r"<em>\1</em>", text)
    return re.sub(r"`([^`]+)`", r"<code>\1</code>", text)


def body(markdown):
    """Markdown to HTML, for the few things a post uses. Fails loudly on anything else."""
    out, lines, i = [], markdown.strip().splitlines(), 0
    while i < len(lines):
        line = lines[i]
        if not line.strip():
            i += 1
        elif line.startswith("```steps"):
            end = lines.index("```", i + 1)
            steps = [row.split(" | ", 1) for row in lines[i + 1:end] if row.strip()]
            assert all(len(step) == 2 for step in steps), "each step is: question | answer"
            items = "\n".join(f'  <li><h3>{inline(q)}</h3><p>{inline(a)}</p></li>' for q, a in steps)
            out.append(f'<ol class="steps">\n{items}\n</ol>')
            i = end + 1
        elif line.startswith("```"):
            raise SystemExit(f"unknown block: {line}")
        elif line.startswith(("## ", "### ")):
            level = 2 if line.startswith("## ") else 3
            text = line[level + 1:].strip()
            slug = re.sub(r"[^a-z0-9]+", "-", text.lower()).strip("-")
            out.append(f'<h{level} id="{slug}">{inline(text)}</h{level}>')
            i += 1
        elif line.startswith("#"):
            raise SystemExit(f"only ## and ### headings: {line}")
        else:
            block = []
            while i < len(lines) and lines[i].strip() and not lines[i].startswith(("#", "```")):
                block.append(lines[i])
                i += 1
            out.append(paragraph_block(block))
    return "\n".join(out)


NUMBERED = re.compile(r"\d+\. ")
LISTISH = re.compile(r"^\s*([-*+]|\d+[.)])\s")   # anything that looks like a list item
RULE = re.compile(r"^\|?\s*:?-{3,}:?\s*(\|\s*:?-{3,}:?\s*)*\|?\s*$")


def cells(row):
    return [cell.strip() for cell in row.strip().strip("|").split("|")]


def paragraph_block(block):
    """One block of lines without a blank line: a list, a table, a quote or a paragraph."""
    rows_ok = all(row.startswith("- ") for row in block) or all(NUMBERED.match(row) for row in block)
    if not rows_ok and any(LISTISH.match(row) for row in block):
        bad = next(row for row in block if LISTISH.match(row))
        raise SystemExit(f"a list starts at the left with '- ' or '1. ', with a blank line before it: {bad}")
    if all(row.startswith("- ") for row in block):
        return "<ul>\n" + "\n".join(f"  <li>{inline(row[2:])}</li>" for row in block) + "\n</ul>"
    if all(NUMBERED.match(row) for row in block):
        first = int(block[0].split(".")[0])
        start = f' start="{first}"' if first != 1 else ""
        return f"<ol{start}>\n" + "\n".join(f"  <li>{inline(NUMBERED.sub('', row, 1))}</li>" for row in block) + "\n</ol>"
    if all(row.startswith(">") for row in block):
        return f"<blockquote><p>{inline(' '.join(row.lstrip('> ').strip() for row in block))}</p></blockquote>"
    if all(row.startswith("|") for row in block):
        if len(block) < 3 or not RULE.match(block[1]):
            raise SystemExit(f"a table needs a header row, a |---| line and at least one row: {block[0]}")
        head, rows = cells(block[0]), [cells(row) for row in block[2:]]
        if any(len(row) != len(head) for row in rows):
            raise SystemExit(f"every table row needs {len(head)} cells: {block[0]}")
        th = "".join(f"<th>{inline(cell)}</th>" for cell in head)
        trs = "\n".join("    <tr>" + "".join(f"<td>{inline(cell)}</td>" for cell in row) + "</tr>" for row in rows)
        return f'<div class="table"><table>\n  <thead><tr>{th}</tr></thead>\n  <tbody>\n{trs}\n  </tbody>\n</table></div>'
    if any(row.startswith(("- ", "|", ">")) or NUMBERED.match(row) for row in block):
        raise SystemExit(f"a list, table or quote needs a blank line before and after it: {block[0]}")
    return f"<p>{inline(' '.join(row.strip() for row in block))}</p>"


def read(path):
    text = path.read_text(encoding="utf-8")
    if not text.startswith("---\n"):
        return None
    assert path.stem != "index", "a post cannot be called index: that is the blog page"
    head, markdown = text[4:].split("\n---\n", 1)
    post = dict(line.split(": ", 1) for line in head.strip().splitlines())
    for key in ("title", "description", "date", "scene", "character"):
        assert post.get(key), f"{path.name} needs {key}"
    if post.get("draft"):
        return None
    post["slug"] = path.stem
    post["day"] = datetime.date.fromisoformat(post["date"])
    post["characters"] = [name.strip() for name in post["character"].split(",")]
    assert post["scene"] in SCENES, f"{path.name}: scene is one of {', '.join(SCENES)}"
    assert all(name in CHARACTERS for name in post["characters"]), f"{path.name}: character is one of {', '.join(CHARACTERS)}"
    assert 1 <= len(post["characters"]) <= 2, f"{path.name}: one or two characters"
    words = len(re.findall(r"\w+", markdown))
    post["minutes"] = max(1, math.ceil(words / 220))
    post["html"] = body(markdown)
    return post


def scene(post, size):
    w, h = SCENES[post["scene"]]
    parts = [f'<img class="land" src="../assets/world-{post["scene"]}.webp" width="{w}" height="{h}" alt=""{size}>']
    for place, name in zip(("one", "two"), post["characters"]):
        cw, ch = CHARACTERS[name]
        parts.append(f'<img class="who {place} {name}" src="../assets/world-{name if name == "server" else "dog-" + name}.webp" '
                     f'width="{cw}" height="{ch}" alt=""{size}>')
    return f'<div class="scene {post["scene"]}" aria-hidden="true">\n    ' + "\n    ".join(parts) + "\n  </div>"


def when(post):
    return f'<time datetime="{post["day"]}">{post["day"].day} {post["day"]:%B %Y}</time>'


def page(title, description, address, main, kind="website", extra="", sky="", csp=CSP):
    esc = lambda text: html.escape(text)
    return f"""<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>{esc(title)}</title>
<meta name="description" content="{esc(description)}">
<meta http-equiv="Content-Security-Policy" content="{csp}">
<link rel="canonical" href="{address}">
<link rel="icon" href="../assets/favicon.png" type="image/png">
<link rel="preload" href="../assets/manrope.woff2" as="font" type="font/woff2" crossorigin>
<link rel="preload" href="../assets/title.woff2" as="font" type="font/woff2" crossorigin>
<script src="../assets/sky.js"></script>
<link rel="stylesheet" href="../assets/style.css">
<link rel="stylesheet" href="../assets/blog.css">
<link rel="stylesheet" href="../assets/night.css">
<meta property="og:type" content="{kind}">
<meta property="og:title" content="{esc(title)}">
<meta property="og:description" content="{esc(description)}">
<meta property="og:url" content="{address}">
<meta property="og:image" content="{URL}/assets/social.jpg">
<meta property="og:image:width" content="1200">
<meta property="og:image:height" content="630">
<meta property="og:image:alt" content="The Ruzzhound dog, a small terrier in a harness with a Ukrainian flag, bites through a glowing cable. Next to it: Stop your Mac from talking to Russia. Free and open source.">
<meta name="twitter:card" content="summary_large_image">{extra}
</head>
<body class="sub blog">
<a class="skip" href="#main">Skip to content</a>

<header class="nav">
  <a class="brand" href="../"><img src="../assets/icon.webp" alt="" width="32" height="32">Ruzzhound</a>
  <nav aria-label="Main">
    <a href="../#how">How it works</a>
    <a href="../#limits">Limits</a>
    <a href="../#questions">Questions</a>
    <a class="keep" href="../apps.html">Apps<span> that call Russia</span></a>
    <a href="./" aria-current="page">Blog</a>
    <a href="https://github.com/lesly/ruzzhound">GitHub</a>
  </nav>
  <button class="daylight" type="button" aria-label="Dark version" aria-pressed="false"><svg class="to-night" viewBox="0 0 24 24" aria-hidden="true"><path d="M20 14.500A8.500 8.500 0 0 1 9.500 4a8.500 8.500 0 1 0 10.500 10.500Z"/></svg><svg class="to-day" viewBox="0 0 24 24" aria-hidden="true"><circle cx="12" cy="12" r="4.200"/><path d="M12 2.500v2M12 19.500v2M2.500 12h2M19.500 12h2M5.300 5.300l1.400 1.400M17.300 17.300l1.400 1.400M18.700 5.300l-1.400 1.400M6.700 17.300l-1.400 1.400"/></svg></button>
  <a class="button small" href="{DOWNLOAD}">Download</a>
</header>

<div class="sky" aria-hidden="true">
  <img class="cloud one" src="../assets/world-cloud-1.webp" width="560" height="288" alt="">
  <img class="cloud two" src="../assets/world-cloud-2.webp" width="560" height="149" alt="">
  <img class="bank" src="../assets/world-cloud-bank.webp" width="2000" height="833" alt="">{sky}
</div>

<main id="main">
{main}
</main>

<div class="ground" aria-hidden="true"><img class="lawn" src="../assets/world-meadow.webp" width="2000" height="1125" loading="lazy" alt=""></div>

<footer>
  <img class="soil" src="../assets/world-underground.webp" width="2000" height="1125" loading="lazy" alt="">
  <div class="foot">
    <div class="about">
      <a class="brand" href="../"><img src="../assets/icon.webp" alt="" width="48" height="48">Ruzzhound</a>
      <p>The free guard dog for your Mac. Made by Lesly Garreau.</p>
    </div>
    <nav aria-label="Footer">
      <div>
        <h2>The dog</h2>
        <a href="../#how">How it works</a>
        <a href="../#limits">Limits</a>
        <a href="../#questions">Questions</a>
        <a href="./">Blog</a>
        <a href="../#chrome">Chrome extension</a>
      </div>
      <div>
        <h2>The list</h2>
        <a href="../apps.html">Apps that call Russia</a>
        <a href="../apps.html#meaning">What it means</a>
        <a href="../propaganda.html">Propaganda links</a>
        <a href="../privacy.html">Privacy</a>
      </div>
      <div>
        <h2>Open source</h2>
        <a href="https://github.com/lesly/ruzzhound">Source code</a>
        <a href="../changelog.html">Changelog</a>
        <a href="https://github.com/lesly/ruzzhound/security">Security</a>
        <a href="https://github.com/lesly/ruzzhound/blob/main/LICENSE">License</a>
      </div>
    </nav>
    <p class="credits">Country lists powered by the <a href="https://www.ipdeny.com">IPDENY.COM IP database</a>. <a href="https://db-ip.com">IP Geolocation by DB-IP</a>.</p>
  </div>
</footer>
<script src="{UMAMI}/script.js" data-website-id="07415179-ed5c-4c11-baa4-f145986b9725" data-domains="ruzzhound.com" data-do-not-track="true" defer></script>
<script src="../assets/page.js" defer></script>
</body>
</html>
"""


def post_page(post, others):
    address = f"{URL}/blog/{post['slug']}.html"
    data = {
        "@context": "https://schema.org", "@type": "BlogPosting", "headline": post["title"], "description": post["description"],
        "datePublished": post["date"], "url": address, "image": f"{URL}/assets/social.jpg",
        "author": {"@type": "Person", "name": "Lesly Garreau", "url": "https://leslygarreau.com"},
        "publisher": {"@type": "Organization", "name": "Ruzzhound", "url": f"{URL}/"},
    }
    extra = f'\n<meta property="article:published_time" content="{post["date"]}">\n' \
            f'<script type="application/ld+json">{json.dumps(data, ensure_ascii=False)}</script>'
    more = ""
    if others:
        cards = "\n".join(card(other, "h3") for other in others[:2])
        more = f'\n  <section class="more-posts" aria-labelledby="more">\n    <h2 id="more">More from the blog</h2>\n    <div class="posts">\n{cards}\n    </div>\n  </section>'
    main = f"""  <article class="post">
    <header class="post-head">
      <p class="crumb"><a href="./">Blog</a></p>
      <h1>{html.escape(post["title"])}</h1>
      <p class="lead">{html.escape(post["description"])}</p>
      <p class="byline"><img src="../assets/icon.webp" alt="" width="40" height="40"><span><strong>Lesly Garreau</strong> {when(post)} · {post["minutes"]} min read</span></p>
      <div class="voice" data-voice-player></div>
      <script src="{VOICE}/player.js?v=4" async></script>
    </header>
  {scene(post, "")}
    <div class="prose">
{post["html"]}
    </div>
    <aside class="post-end">
      <img src="../assets/world-dog-sit.webp" width="800" height="1123" alt="" loading="lazy">
      <div>
        <h2>Let the dog watch your Mac</h2>
        <p>Ruzzhound is free and open source. It blocks connections to Russia and shows you which app tried.</p>
        <a class="button" href="{DOWNLOAD}">Download for Mac</a>
      </div>
    </aside>
  </article>{more}"""
    return page(f"{post['title']} | Ruzzhound blog", post["description"], address, main, "article", extra, csp=POST_CSP)


def card(post, heading="h2"):
    return f"""      <a class="post-card" href="{post["slug"]}.html">
        {scene(post, ' loading="lazy"').replace(chr(10) + "    ", chr(10) + "          ").replace("  </div>", "        </div>")}
        <div class="card-text">
          <p class="meta">{when(post)} · {post["minutes"]} min read</p>
          <{heading}>{html.escape(post["title"])}</{heading}>
          <p>{html.escape(post["description"])}</p>
          <span class="read">Read the story</span>
        </div>
      </a>"""


def main():
    posts = sorted(filter(None, (read(path) for path in POSTS.glob("*.md"))), key=lambda post: post["day"], reverse=True)
    assert posts, "no posts"
    OUT.mkdir(exist_ok=True)
    for old in OUT.glob("*.html"):
        old.unlink()
    cards = "\n".join(card(post) for post in posts)
    index = f"""  <section class="page wider blog-index">
    <h1>Blog</h1>
    <p>Notes from building Ruzzhound: what the dog finds, how it works, and what comes next.</p>
    <div class="posts">
{cards}
    </div>
  </section>"""
    (OUT / "index.html").write_text(page("Ruzzhound blog", "Notes from building Ruzzhound, the free Mac app that blocks connections to Russia: what it finds, how it works, and what comes next.",
                                         f"{URL}/blog/", index, sky='\n  <img class="digger" src="../assets/world-dog-dig.webp" width="900" height="622" alt="">'), encoding="utf-8")
    for post in posts:
        (OUT / f"{post['slug']}.html").write_text(post_page(post, [other for other in posts if other is not post]), encoding="utf-8")

    START, END = "  <!-- blog -->\n", "  <!-- end of blog -->\n"
    sitemap = SITEMAP.read_text(encoding="utf-8")
    before, rest = sitemap.split(START)
    urls = [f"  <url><loc>{URL}/blog/</loc></url>\n"] + [f"  <url><loc>{URL}/blog/{post['slug']}.html</loc><lastmod>{post['date']}</lastmod></url>\n" for post in posts]
    SITEMAP.write_text(before + START + "".join(urls) + END + rest.split(END)[1], encoding="utf-8")
    print(f"{len(posts)} posts, newest {posts[0]['slug']}")


if __name__ == "__main__":
    main()
