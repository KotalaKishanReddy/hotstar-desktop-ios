#!/usr/bin/env python3
"""Generate HotstarWrapper/blocker.json + cosmetic.json from EasyList.

WKContentRuleList (the only network filter a WKWebView allows) cannot run
uBlock Origin itself, so this converts the plain-domain and simple-path
network rules from EasyList/EasyPrivacy into content rules, plus the
generic cosmetic selectors into a hide-list. Run: python3 tools/generate_blocker.py
"""
import json
import pathlib
import re
import urllib.request

ROOT = pathlib.Path(__file__).resolve().parent.parent
OUT = ROOT / "HotstarWrapper"
SOURCES = [
    "https://easylist.to/easylist/easylist.txt",
    "https://raw.githubusercontent.com/uBlockOrigin/uAssets/master/filters/filters.txt",
]
MAX_RULES = 10000      # WebKit compile stays fast enough; store caches after first compile
MAX_COSMETIC = 500

# Always first, whatever EasyList says (ad/tracker networks seen on streaming sites).
MANUAL_DOMAINS = [
    "doubleclick.net", "googlesyndication.com", "googleadservices.com",
    "google-analytics.com", "amazon-adsystem.com", "taboola.com",
    "outbrain.com", "criteo.com", "pubmatic.com", "rubiconproject.com",
    "smartadserver.com", "adnxs.com", "openx.net", "casalemedia.com",
    "scorecardresearch.com", "quantserve.com", "yieldmo.com",
    "sharethrough.com", "triplelift.com", "gumgum.com", "nativo.com",
    "revcontent.com", "smaato.com", "inmobi.com", "vungle.com",
]

DOMAIN_RE = re.compile(r"^[a-z0-9]([a-z0-9-]*[a-z0-9])?(\.[a-z0-9]([a-z0-9-]*[a-z0-9])?)+$")
SIMPLE_SELECTOR_RE = re.compile(r"^([a-zA-Z][\w-]*|\.[\w-]+|#[\w-]+|[a-zA-Z][\w-]*\.[\w-]+)$")


def esc(text: str) -> str:
    return re.escape(text)


def domain_rule(domain: str) -> dict:
    return {"action": {"type": "block"},
            "trigger": {"url-filter": f"(^|://|\\.){esc(domain)}([^a-zA-Z0-9_-]|$)"}}


def path_rule(pattern: str) -> dict | None:
    """Turn an EasyList pattern (already stripped of || and ^) into a url-filter."""
    pattern = pattern.split("$")[0]  # drop options ($third-party, etc.)
    if not pattern or ".." in pattern:
        return None
    regex = ".*".join(esc(part) for part in pattern.split("*"))
    return {"action": {"type": "block"}, "trigger": {"url-filter": regex}}


def main() -> None:
    domain_sources: dict[str, set[int]] = {}
    domain_order: list[str] = []
    path_candidates: list[dict] = []
    cosmetic: set[str] = set()
    current_source = 0

    def add_domain(domain: str) -> None:
        domain = domain.lower().strip()
        if DOMAIN_RE.match(domain):
            if domain not in domain_sources:
                domain_order.append(domain)
                domain_sources[domain] = set()
            domain_sources[domain].add(current_source)

    for d in MANUAL_DOMAINS:  # guarantee manual domains are present and ranked first
        add_domain(d)

    for url_index, url in enumerate(SOURCES):
        current_source = url_index
        req = urllib.request.Request(url, headers={"User-Agent": "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7)"})
        text = urllib.request.urlopen(req, timeout=30).read().decode("utf-8", "replace")
        for line in text.splitlines():
            line = line.strip()
            if not line or line.startswith(("!", "[")):
                continue
            if "##" in line and "@@" not in line:  # generic cosmetic, e.g. ##.ad-banner
                sel = line.split("##", 1)[1].strip()
                domain_part = line.split("##", 1)[0]
                if not domain_part and SIMPLE_SELECTOR_RE.match(sel):
                    cosmetic.add(sel)
                continue
            if line.startswith("@@"):
                continue  # exception rules: not convertible, skip
            if line.startswith("||"):
                rest = line[2:].split("$")[0].rstrip("^")
                host, _, path = rest.partition("/")
                if path:  # ||domain/path^ -> path candidate (only ad-looking ones)
                    if re.search(r"ad|banner|promo|sponsor|track", path + host):
                        r = path_rule(f"{host}/{path}".rstrip("^"))
                        if r:
                            path_candidates.append(r)
                elif DOMAIN_RE.match(host.lower()):
                    add_domain(host)
            elif line.startswith("/") and line.endswith("/") and len(line) > 2:
                if re.search(r"ad|track|banner|doubleclick|analytics", line):
                    r = path_rule(line.strip("/"))
                    if r:
                        path_candidates.append(r)

    # Domains in several lists first (highest confidence), manual ones first
    # of all, then the rest in first-seen order, up to the rule cap.
    order_index = {d: i for i, d in enumerate(domain_order)}
    ranked = sorted(domain_order,
                    key=lambda d: (d not in MANUAL_DOMAINS, -len(domain_sources[d]), order_index[d]))
    rules = [domain_rule(d) for d in ranked[:MAX_RULES]]
    rules.extend(path_candidates[: MAX_RULES - len(rules)])
    assert len(domain_order) > 1000, f"only {len(domain_order)} domains parsed - list format changed?"
    # Class selectors hide whole ad blocks; ids/tags after. Keeps the cap useful.
    cosmetic_list = sorted(cosmetic, key=lambda s: (0 if s.startswith(".") else 1 if s.startswith("#") else 2, s))[:MAX_COSMETIC]

    (OUT / "blocker.json").write_text(json.dumps(rules, indent=1) + "\n")
    (OUT / "cosmetic.json").write_text(json.dumps(cosmetic_list, indent=1) + "\n")
    print(f"blocker.json: {len(rules)} rules ({len(domain_order)} domains known) ; "
          f"cosmetic.json: {len(cosmetic_list)} selectors")


if __name__ == "__main__":
    main()
