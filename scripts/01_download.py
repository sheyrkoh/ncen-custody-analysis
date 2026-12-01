"""Download and extract every quarterly Form N-CEN data set from the SEC.

Reads the list of zip files from the SEC's N-CEN data sets page, downloads
any that aren't already in data/raw/zips/, and extracts each one into
data/raw/<quarter>/ (for example data/raw/2025q1/).

Needs the SEC_USER_AGENT environment variable set to "Name email".
"""

import os
import re
import shutil
import time
import zipfile
from pathlib import Path
from urllib.parse import urljoin

import requests

PAGE_URL = "https://www.sec.gov/data-research/sec-markets-data/form-n-cen-data-sets"
HEADERS = {"User-Agent": os.environ["SEC_USER_AGENT"]}

PROJECT_ROOT = Path(__file__).resolve().parent.parent
RAW_DIR = PROJECT_ROOT / "data" / "raw"
ZIP_DIR = RAW_DIR / "zips"

PAUSE_SECONDS = 1  # SEC limit is 10 requests a second, so this is very safe


def quarter_from_url(url):
    """'.../2025q1_ncen_0.zip' -> '2025q1'. Returns None for other files."""
    name = url.rsplit("/", 1)[-1]
    match = re.match(r"(\d{4}q[1-4])_ncen.*\.zip$", name)
    return match.group(1) if match else None


def get_zip_links():
    """Return the N-CEN zip URLs from the SEC page, oldest quarter first."""
    resp = requests.get(PAGE_URL, headers=HEADERS, timeout=30)
    resp.raise_for_status()

    hrefs = re.findall(r'href="([^"]+\.zip)"', resp.text)
    links = {urljoin(PAGE_URL, h) for h in hrefs}  # set removes duplicates
    links = [link for link in links if quarter_from_url(link) is not None]

    quarters = [quarter_from_url(link) for link in links]
    if len(set(quarters)) != len(quarters):
        raise ValueError("More than one zip for the same quarter, check the SEC page")

    return sorted(links, key=quarter_from_url)


def download(url, dest):
    """Save url to dest. Returns True if downloaded, False if already there."""
    if dest.exists():
        print(f"  already have {dest.name}")
        return False

    tmp = dest.with_suffix(".part")
    with requests.get(url, headers=HEADERS, timeout=120, stream=True) as resp:
        resp.raise_for_status()
        with open(tmp, "wb") as f:
            for chunk in resp.iter_content(chunk_size=1024 * 1024):
                f.write(chunk)
    tmp.replace(dest)
    print(f"  downloaded {dest.name} ({dest.stat().st_size / 1e6:.1f} MB)")
    return True


def extract(zip_path, out_dir):
    """Extract every file in the zip straight into out_dir (no subfolders)."""
    out_dir.mkdir(parents=True, exist_ok=True)
    count = 0
    with zipfile.ZipFile(zip_path) as zf:
        for member in zf.infolist():
            if member.is_dir():
                continue
            name = Path(member.filename).name
            with zf.open(member) as src, open(out_dir / name, "wb") as dst:
                shutil.copyfileobj(src, dst)
            count += 1
    print(f"  extracted {count} files to {out_dir.relative_to(PROJECT_ROOT)}")


def main():
    ZIP_DIR.mkdir(parents=True, exist_ok=True)
    links = get_zip_links()
    print(f"Found {len(links)} zip files: {quarter_from_url(links[0])} to {quarter_from_url(links[-1])}")

    for url in links:
        quarter = quarter_from_url(url)
        print(quarter)
        zip_path = ZIP_DIR / url.rsplit("/", 1)[-1]
        downloaded = download(url, zip_path)
        extract(zip_path, RAW_DIR / quarter)
        if downloaded:
            time.sleep(PAUSE_SECONDS)

    print("Done")


if __name__ == "__main__":
    main()