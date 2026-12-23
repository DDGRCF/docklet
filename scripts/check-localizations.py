"""Validate matching native catalogs without the Android SDK or Xcode."""
from pathlib import Path
import re
import xml.etree.ElementTree as ET

ROOT = Path(__file__).resolve().parents[1]


def android(directory):
    result = {}
    for path in sorted((ROOT / "android/app/src/main/res" / directory).glob("*strings.xml")):
        for item in ET.parse(path).getroot():
            key = item.tag + "/" + item.attrib["name"]
            if key in result:
                raise ValueError(f"{path}: duplicate {key}")
            if item.tag == "plurals":
                other = item.find("item[@quantity='other']")
                if other is None or any(placeholders(form.text) != placeholders(other.text) for form in item):
                    raise ValueError(f"{path}: invalid plurals for {key}")
                result[key] = other.text
            else:
                result[key] = item.text or ""
    return result


def ios(language, name):
    path = ROOT / f"ios/Resources/Localization/{language}.lproj/{name}.strings"
    result = {}
    for number, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
        if not line.strip() or line.startswith("//"):
            continue
        entry = re.fullmatch(r'"((?:[^"\\]|\\.)*)"\s*=\s*"((?:[^"\\]|\\.)*)";', line)
        if not entry or entry[1] in result:
            raise ValueError(f"{path}:{number}: invalid or duplicate entry")
        result[entry[1]] = entry[2]
    return result


def placeholders(value):
    return sorted(re.findall(r"%%|%(?:\d+\$)?(?:lld|@|s|d|\.\d+f)", value))


def check(name, en, zh):
    if not en or en.keys() != zh.keys():
        raise ValueError(f"{name}: mismatched keys {en.keys() ^ zh.keys()}")
    for key, value in en.items():
        if placeholders(value) != placeholders(zh[key]):
            raise ValueError(f"{name}: different format arguments for {key}")
    print(f"{name}: {len(en)} localized entries")


check("Android", android("values"), android("values-zh"))
for catalog in ("Localizable", "InfoPlist"):
    check("iOS " + catalog, ios("en", catalog), ios("zh-Hans", catalog))
