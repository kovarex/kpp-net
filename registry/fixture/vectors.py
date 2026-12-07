# The numbers in src/RegistryTests.kpp's suite Crypto, printed: SHA-512 digests by Python's hashlib, and Ed25519
# signatures by the cryptography package (pip install cryptography) from fixed seeds, RFC 8032's first three and then
# SHA-256 of a counter. Run with python3 -I vectors.py; the output does not change.
import hashlib, sys
from cryptography.hazmat.primitives.asymmetric.ed25519 import Ed25519PrivateKey
from cryptography.hazmat.primitives import serialization

def pattern(n, salt):
    return bytes(((i * 7 + salt) & 0xff) for i in range(n))

# SHA-512: lengths 0..299 of pattern(n, n), each digest, all of them hashed with SHA-256.
joined = b"".join(hashlib.sha512(pattern(n, n)).digest() for n in range(300))
print("// sha256 of the SHA-512 digests of pattern(n, n), n = 0..299:", hashlib.sha256(joined).hexdigest())
print("// sha512 of 1,000,000 'a':", hashlib.sha512(b"a" * 1000000).hexdigest())
print("// sha512 of abc:", hashlib.sha512(b"abc").hexdigest())
print("// sha512 of empty:", hashlib.sha512(b"").hexdigest())
m896 = b"abcdefghbcdefghicdefghijdefghijkefghijklfghijklmghijklmnhijklmnoijklmnopjklmnopqklmnopqrlmnopqrsmnopqrstnopqrstu"
print("// sha512 of the 896-bit message:", hashlib.sha512(m896).hexdigest())

def raw(key):
    return key.public_key().public_bytes(serialization.Encoding.Raw, serialization.PublicFormat.Raw)

rfc = [
    ("9d61b19deffd5a60ba844af492ec2cc44449c5697b326919703bac031cae7f60", ""),
    ("4ccd089b28ff96da9db6c346ec114e0f5b8a319f35aba624da8cf6ed4fb8a6fb", "72"),
    ("c5aa8df43f9f837bedb7442f31dcb7b166d38535076f094b85ce3a2e0b4458f7", "af82"),
]
print("// RFC 8032 7.1, tests 1 to 3: public key, message, signature")
for seed, msg in rfc:
    k = Ed25519PrivateKey.from_private_bytes(bytes.fromhex(seed))
    sig = k.sign(bytes.fromhex(msg))
    print('{"%s", "%s", "%s"},' % (raw(k).hex(), msg, sig.hex()))
print("// generated: public key, length of pattern(length, i), signature")
for i in range(24):
    seed = hashlib.sha256(b"kpp-registry-test %d" % i).digest()
    k = Ed25519PrivateKey.from_private_bytes(seed)
    n = (i * 37) % 260
    sig = k.sign(pattern(n, i))
    print('{"%s", %d, "%s"},' % (raw(k).hex(), n, sig.hex()))
