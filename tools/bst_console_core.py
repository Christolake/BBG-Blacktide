"""Offline console operations using the RC1 public document format.

No network, SavedVariables, credential persistence or release automation.
Only signed public documents are written by the bundle functions.
"""
import hashlib
import re
import time
from pathlib import Path
from bst_admin import anchors, checked_name, modulus, sign, STEP, EXP, PREFIX

DOMAIN = "US:RPPVP:Horde:blacktide"
GUILDS = {"blacktide": 3, "tiderises": 2}
MAX_POLICY_DAYS = 365
MAX_ROSTER_DAYS = 90


def verify(text, signature, public):
    if not re.fullmatch(r"[0-9a-f]{512}", signature):
        return False
    n = int(modulus(public), 16)
    s = int(signature, 16)
    if s >= n:
        return False
    digest = PREFIX + hashlib.sha256(text.encode("utf-8")).digest()
    em = b"\x00\x01" + b"\xff" * (256 - len(digest) - 3) + b"\x00" + digest
    return pow(s, EXP, n) == int.from_bytes(em, "big")


def read_text(path, limit):
    with Path(path).open("rb") as stream:
        raw = stream.read(limit + 1)
    if len(raw) > limit:
        raise ValueError("Document is too large.")
    return raw.decode("utf-8")


def roster(text, guild):
    if guild not in GUILDS or len(text.encode("utf-8")) > 8192:
        raise ValueError("Unsupported guild or oversized roster.")
    rows = text.strip().splitlines()
    if not rows or rows.pop(0) != "ROSTER1":
        raise ValueError("Use an officer roster exported by Blacktide.")
    names = {}
    for line in rows:
        rank, sep, name = line.partition("|")
        if not sep or rank not in ("0", "1", "2", "3") or int(rank) > GUILDS[guild] or not checked_name(name):
            raise ValueError("Invalid officer name or rank.")
        if name.lower() in names:
            raise ValueError("Duplicate character.")
        names[name.lower()] = (rank, name)
    if not 1 <= len(names) <= 40 or sum(r == "0" for r, _ in names.values()) != 1:
        raise ValueError("The roster needs exactly one guild master and at most 40 officers.")
    out = "ROSTER1\n" + "\n".join(f"{r}|{n}" for r, n in (names[k] for k in sorted(names)))
    if len(out.encode("utf-8")) > 4096:
        raise ValueError("Roster exceeds game limits.")
    return out


def recovery_state(document=None, keys=None):
    keys = anchors() if keys is None else keys
    if document is None:
        return 0, modulus(keys["Guild Master"])
    parts = document.split("\n", 2)
    if len(parts) != 3 or parts[0] != "K" or not verify(parts[2], parts[1], keys["Backup (offline)"]):
        raise ValueError("Recovery document is not signed by the trusted backup.")
    m = re.fullmatch(r"BST-RECOVERY-1\|([^|]+)\|([1-9][0-9]{0,2})\|([0-9a-f]{512})", parts[2])
    if not m or m[1] != DOMAIN:
        raise ValueError("Recovery document belongs to another Company.")
    epoch, root = int(m[2]), modulus(m[3])
    if root in keys.values():
        raise ValueError("Recovery cannot reuse an existing authority.")
    return epoch, root


def policy_version(document, epoch, root):
    if document is None:
        return epoch * STEP + 1
    parts = document.split("\n", 3)
    if len(parts) != 4 or parts[:2] != ["P", "gm"] or not verify(parts[3], parts[2], root):
        raise ValueError("Previous policy is not signed by the active GM authority.")
    header = parts[3].split("\n", 1)[0]
    m = re.fullmatch(r"BST(?:2|3)\|([^|]+)\|([1-9][0-9]{0,11})\|([0-9]+)\|([0-9]+)\|([a-z,]+)(?:\|[^|]+\|[^|]+)?", header)
    if not m or m[1] != DOMAIN or m[5] != ",".join(sorted(GUILDS)):
        raise ValueError("Unsupported policy. The console must not change membership or delegations.")
    v = int(m[2])
    if not epoch * STEP < v < (epoch + 1) * STEP - 1:
        raise ValueError("Policy revision conflicts with the active recovery generation.")
    return v + 1


def build_bundle(rosters, private, *, delegations=None, gm_updates=None, gm_signers=None, previous_policy=None, recovery=None, keys=None, now=None):
    """Initial seal or renewal of BOTH guilds; sign every document before writing."""
    if set(rosters) != set(GUILDS):
        raise ValueError("Both Company guilds must provide rosters.")
    keys = anchors() if keys is None else keys
    epoch, root = recovery_state(recovery, keys)
    version = policy_version(previous_policy, epoch, root)
    now = int(time.time()) if now is None else int(now)
    if not 0 < now < 10**12 - MAX_POLICY_DAYS * 86400:
        raise ValueError("Invalid computer clock.")
    private = clean_private(private)
    parsed = {g: roster(raw, g) for g, raw in rosters.items()}
    policy = f"BST2|{DOMAIN}|{version}|{now}|{now+MAX_POLICY_DAYS*86400}|{','.join(sorted(GUILDS))}"
    used = set(keys.values()) | {root}
    rows = []
    masters = {g: next(line[2:] for line in parsed[g].splitlines()[1:] if line.startswith("0|")) for g in GUILDS}
    def add(guild, ident, name, public):
        public = modulus(public)
        if public in used or not checked_name(name) or name not in [x.partition("|")[2] for x in parsed[guild].splitlines()[1:]]:
            raise ValueError("Delegate must be a current named officer with an independent key.")
        used.add(public)
        rows.append(f"{ident}|officer-roster|{guild}|{name}|{now}|{now+MAX_POLICY_DAYS*86400}|{public}")
    if gm_updates is not None:
        signers = masters if gm_signers is None else gm_signers
        if set(signers) != set(GUILDS):
            raise ValueError("Select the GM update signer for each guild.")
        for guild, name in signers.items():
            ranks = {line[2:]: int(line[0]) for line in parsed[guild].splitlines()[1:]}
            if ranks.get(name) not in ((0, 1) if guild == "blacktide" else (0,)):
                raise ValueError("GM update signer must be an eligible leadership character.")
        if set(gm_updates) != set(GUILDS) or not set(delegations or {}).issubset(GUILDS):
            raise ValueError("Each guild master needs a separate update key.")
        policy = policy.replace("BST2|", "BST3|", 1) + "|" + "|".join(masters[g] for g in sorted(GUILDS))
        for guild in sorted(GUILDS):
            add(guild, "gm-" + guild, signers[guild], gm_updates[guild])
            if guild in (delegations or {}):
                name, public = delegations[guild]
                if name in (masters[guild], signers[guild]):
                    raise ValueError("Optional delegate must be a different officer.")
                add(guild, "roster-" + guild, name, public)
    else:
        if previous_policy and previous_policy.split("\n", 3)[3].startswith("BST3|"):
            raise ValueError("Protected policy requires GM update keys.")
        if delegations is None or set(delegations) != set(GUILDS):
            raise ValueError("Both guilds need a named delegated authority.")
        for guild in sorted(delegations):
            name, public = delegations[guild]
            add(guild, "roster-" + guild, name, public)
    policy += "\n" + "\n".join(sorted(rows))
    documents = {"01-company-policy.txt": f"P\ngm\n{sign(policy, root, private)}\n{policy}"}
    for i, guild in enumerate(sorted(GUILDS), 2):
        head = f"{DOMAIN}|{version}|root-roster|officer-roster|{guild}|guild-master|{now}|{now+MAX_ROSTER_DAYS*86400}|1"
        payload = parsed[guild]
        signed = f"BST-RECORD-1|{head}|{hashlib.sha256(payload.encode()).hexdigest()}"
        documents[f"0{i}-{guild}-officers.txt"] = f"R\n{head}|{sign(signed, root, private)}\n{payload}"
    return version, documents


def clean_private(text):
    value = "".join(text.split()).lower()
    if not re.fullmatch(r"[0-9a-f]{1,512}", value):
        raise ValueError("Invalid private authority key format.")
    return value


def create_recovery(new_public, new_private, backup_private, previous=None, *, keys=None):
    keys = anchors() if keys is None else keys
    epoch, old = recovery_state(previous, keys)
    n = modulus(new_public)
    if epoch >= 999 or n == old or n in keys.values():
        raise ValueError("Choose a new independent authority.")
    # Prove possession before revoking the current authority.
    sign("Blacktide recovery possession check", n, clean_private(new_private))
    payload = f"BST-RECOVERY-1|{DOMAIN}|{epoch+1}|{n}"
    sig = sign(payload, keys["Backup (offline)"], clean_private(backup_private))
    return epoch + 1, {"00-recovery.txt": f"K\n{sig}\n{payload}"}


def create_authority():
    # Standard OS-backed RSA generation, not a custom random number algorithm.
    from cryptography.hazmat.primitives.asymmetric import rsa
    return rsa.generate_private_key(public_exponent=EXP, key_size=2048)


def encrypted_authority(key, password):
    from cryptography.hazmat.primitives import serialization
    if len(password) < 16:
        raise ValueError("Use a vault passphrase of at least 16 characters.")
    return key.private_bytes(serialization.Encoding.PEM, serialization.PrivateFormat.PKCS8,
                             serialization.BestAvailableEncryption(password.encode("utf-8")))


def unlock_authority(path, password):
    from cryptography.hazmat.primitives import serialization
    from cryptography.hazmat.primitives.asymmetric import rsa
    with Path(path).open("rb") as stream:
        raw = stream.read(16385)
    if len(raw) > 16384 or not raw.startswith(b"-----BEGIN ENCRYPTED PRIVATE KEY-----"):
        raise ValueError("Choose an encrypted authority file.")
    key = serialization.load_pem_private_key(raw, password.encode("utf-8"))
    if not isinstance(key, rsa.RSAPrivateKey) or key.key_size != 2048 or key.public_key().public_numbers().e != EXP:
        raise ValueError("Invalid authority key.")
    numbers = key.private_numbers()
    return f"{numbers.public_numbers.n:0512x}", f"{numbers.d:x}"


def write_bundle(parent, folder, documents):
    """No overwrite. Fail closed and remove incomplete output on errors."""
    if not documents or not re.fullmatch(r"[a-zA-Z0-9_-]+", folder):
        raise ValueError("Invalid output bundle.")
    target = Path(parent) / folder
    target.mkdir(mode=0o700)
    created = []
    try:
        for name, value in documents.items():
            if not re.fullmatch(r"[0-9]{2}-[a-z0-9-]+\.txt", name) or not value.startswith(("P\n", "R\n", "K\n")):
                raise ValueError("Refusing unexpected output.")
            file = target / name
            with file.open("x", encoding="utf-8", newline="\n") as stream:
                created.append(file)
                stream.write(value)
        return target
    except Exception:
        for file in created:
            file.unlink(missing_ok=True)
        target.rmdir()
        raise
