"""Write latest.json for a release: python3 tools/make_latest.py <zip> <Vn>
Reads the CHANGELOG entry for <Vn> from the HTML inside the zip."""
import hashlib, json, re, sys, zipfile, datetime

REPO = "sam-idrissi/io-link-schema-tool"
zpath, ver = sys.argv[1], sys.argv[2]
data = open(zpath, "rb").read()
sha = hashlib.sha256(data).hexdigest()
z = zipfile.ZipFile(zpath)
name = next(n for n in z.namelist() if n.replace("\\", "/").endswith("IO-Link Schema Tool.html"))
html = z.read(name).decode("utf-8")
m = re.search(r'\{v:"' + re.escape(ver) + r'", date:"([^"]*)", items:\[(.*?)\]\}', html, re.S)
date, items = (m.group(1), re.findall(r'"((?:[^"\\]|\\.)*)"', m.group(2))) if m else (str(datetime.date.today()), [])
items = [json.loads('"' + i + '"') for i in items]
asset = zpath.replace("\\", "/").split("/")[-1]
out = {
    "version": ver,
    "date": date,
    "items": items,
    "zip": f"https://raw.githubusercontent.com/{REPO}/main/releases/{asset}",
    "sha256": sha,
    "page": f"https://github.com/{REPO}/raw/main/releases/{asset}",
}
open("latest.json", "w", encoding="utf-8").write(json.dumps(out, indent=2, ensure_ascii=False) + "\n")
print(json.dumps(out, indent=2, ensure_ascii=False))
