#!/usr/bin/env python3
"""Print the path of the favicon (Chromium family or Firefox/Zen) for the page whose title is argv[1]."""
import glob, hashlib, os, shutil, sqlite3, sys, tempfile

title = sys.argv[1] if len(sys.argv) > 1 else ""
if not title:
    sys.exit(1)

cache = os.path.join(os.environ.get("XDG_CACHE_HOME", os.path.expanduser("~/.cache")), "famas.media-plus", "favicons")
os.makedirs(cache, exist_ok=True)
roots = [os.path.expanduser(p) for p in (
    "~/.config/google-chrome", "~/.config/chromium", "~/.config/BraveSoftware/Brave-Browser",
    "~/.config/microsoft-edge", "~/.config/vivaldi")]
gecko_roots = [os.path.expanduser(p) for p in ("~/.config/zen", "~/.zen", "~/.mozilla/firefox")]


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


def query_gecko(profile, db_name, sql, args):
    """Read a Firefox-family sqlite DB, including its WAL (live data sits there)."""
    d = tempfile.mkdtemp(dir=cache)
    try:
        for suffix in ("", "-wal"):
            src = os.path.join(profile, db_name + suffix)
            if os.path.exists(src):
                shutil.copyfile(src, os.path.join(d, db_name + suffix))
        con = sqlite3.connect(os.path.join(d, db_name))
        try:
            return con.execute(sql, args).fetchone()
        finally:
            con.close()
    except (OSError, sqlite3.Error):
        return None
    finally:
        shutil.rmtree(d, ignore_errors=True)


def gecko_favicon():
    best = None  # (last_visit, profile, url)
    for root in gecko_roots:
        for places in glob.glob(os.path.join(root, "*", "places.sqlite")):
            profile = os.path.dirname(places)
            row = query_gecko(profile, "places.sqlite",
                              "select url, last_visit_date from moz_places where title = ? "
                              "order by last_visit_date desc limit 1", (title,))
            if row and (best is None or (row[1] or 0) > best[0]):
                best = (row[1] or 0, profile, row[0])
    if not best:
        return None
    out = os.path.join(cache, hashlib.sha1(best[2].encode()).hexdigest() + ".ico")
    if os.path.exists(out):
        return out
    host = best[2].split("/")[2] if best[2].count("/") >= 2 else ""
    row = query_gecko(best[1], "favicons.sqlite",
                      "select i.data from moz_icons i "
                      "left join moz_icons_to_pages ip on ip.icon_id = i.id "
                      "left join moz_pages_w_icons p on p.id = ip.page_id "
                      "where i.data is not null and (p.page_url = ? or i.icon_url like ?) "
                      "order by (p.page_url = ?) desc, i.width desc limit 1",
                      (best[2], "%://" + host + "/%", best[2]))
    if not row or not row[0]:
        return None
    with open(out, "wb") as f:
        f.write(row[0])
    return out


best = None  # (last_visit, profile dir, url)
for root in roots:
    for hist in glob.glob(os.path.join(root, "*", "History")):
        row = query(hist, "select url, last_visit_time from urls where title = ? order by last_visit_time desc limit 1", (title,))
        if row and (best is None or row[1] > best[0]):
            best = (row[1], os.path.dirname(hist), row[0])
if not best:
    gecko = gecko_favicon()
    if not gecko:
        sys.exit(1)
    print(gecko)
    sys.exit(0)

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
