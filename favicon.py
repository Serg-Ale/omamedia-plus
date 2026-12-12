#!/usr/bin/env python3
"""Print the path of the Chromium-family favicon for the page whose title is argv[1]."""
import glob, hashlib, os, shutil, sqlite3, sys, tempfile

title = sys.argv[1] if len(sys.argv) > 1 else ""
if not title:
    sys.exit(1)

cache = os.path.join(os.environ.get("XDG_CACHE_HOME", os.path.expanduser("~/.cache")), "famas.media-plus", "favicons")
os.makedirs(cache, exist_ok=True)
roots = [os.path.expanduser(p) for p in (
    "~/.config/google-chrome", "~/.config/chromium", "~/.config/BraveSoftware/Brave-Browser",
    "~/.config/microsoft-edge", "~/.config/vivaldi")]


def query(db, sql, args):
    tmp = tempfile.mktemp(dir=cache)
    try:
        shutil.copyfile(db, tmp)  # live DB is locked by the browser
        con = sqlite3.connect(tmp)
        try:
            return con.execute(sql, args).fetchone()
        finally:
            con.close()
    except (OSError, sqlite3.Error):
        return None
    finally:
        if os.path.exists(tmp):
            os.unlink(tmp)


best = None  # (last_visit, profile dir, url)
for root in roots:
    for hist in glob.glob(os.path.join(root, "*", "History")):
        row = query(hist, "select url, last_visit_time from urls where title = ? order by last_visit_time desc limit 1", (title,))
        if row and (best is None or row[1] > best[0]):
            best = (row[1], os.path.dirname(hist), row[0])
if not best:
    sys.exit(1)

out = os.path.join(cache, hashlib.sha1(best[2].encode()).hexdigest() + ".png")
if not os.path.exists(out):
    row = query(os.path.join(best[1], "Favicons"),
                "select b.image_data from icon_mapping m join favicon_bitmaps b on b.icon_id = m.icon_id "
                "where m.page_url = ? order by b.width desc limit 1", (best[2],))
    if not row or not row[0]:
        sys.exit(1)
    with open(out, "wb") as f:
        f.write(row[0])
print(out)
