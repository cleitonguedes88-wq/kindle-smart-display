"""Exercise release transition authorizations with disposable real RSA keys."""
import subprocess
import tempfile
import unittest
from pathlib import Path
from ota_transitions import alternate, metadata, next_set, set_digest, read_signed, validate_checkout

A, B, C, D, E = [x*64 for x in "abcde"]


def manifest(seq, payload, base):
    return (f"KSD-OTA-RELEASE-V1\nproject=kindle-smart-display\nchannel=stable\n"
            f"sequence={seq}\nversion=1.10.{seq}\nexpires=1801151754\n"
            f"size=100\nsha256={payload}\nbase_sha256={base}\npayload=ksd-main.lua\n").encode()


class Transitions(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.key, self.pub = self.root/"private", self.root/"ksd_public.pem"
        subprocess.run(["openssl","genpkey","-algorithm","RSA","-pkeyopt","rsa_keygen_bits:3072",
                        "-out",str(self.key)], check=True, capture_output=True)
        subprocess.run(["openssl","pkey","-in",str(self.key),"-pubout","-out",str(self.pub)],check=True,capture_output=True)

    def signed(self, folder, canonical, entries):
        folder.mkdir(exist_ok=True)
        (folder/"ksd_public.pem").write_bytes(self.pub.read_bytes())
        (folder/"ksd-manifest.txt").write_bytes(canonical)
        def sign(path, sig):
            subprocess.run(["openssl","dgst","-sha256","-sign",str(self.key),"-out",str(sig),str(path)],
                           check=True,capture_output=True)
        sign(folder/"ksd-manifest.txt", folder/"ksd-manifest.sig")
        f=folder/"ksd-transitions";f.mkdir(exist_ok=True)
        for base,raw in entries.items():
            p=f/(base+".txt");p.write_bytes(raw);sign(p,f/(base+".sig"))

    def test_progression_and_tampering(self):
        old, new, later = manifest(52,B,A), manifest(53,C,B), manifest(54,D,C)
        first = next_set(old, {}, new)
        self.assertEqual(first, {A:alternate(new,A)})
        second = next_set(new,first,later)
        self.assertEqual(set(second),{A,B})
        for base,raw in second.items():
            self.assertEqual(metadata(raw),dict(metadata(later),base_sha256=base))
        self.assertNotEqual(set_digest(first),set_digest(second))
        self.assertEqual(set_digest(second),set_digest(dict(reversed(list(second.items())))))
        baseline,current=self.root/"baseline",self.root/"current"
        self.signed(baseline,new,first)
        self.signed(current,later,second)
        validate_checkout(current,baseline)
        self.assertEqual(read_signed(current,later,self.pub),second)
        f=current/"ksd-transitions"
        # Even signed metadata for another target or unsupported base cannot be accepted.
        p=f/(A+".txt"); signed=(f/(A+".sig")).read_bytes()
        p.write_bytes(alternate(later,A)+b"X")
        with self.assertRaises(ValueError):read_signed(current,later,self.pub)
        p.write_bytes(second[A]);(f/(A+".sig")).write_bytes(bytes([signed[0]^1])+signed[1:])
        with self.assertRaises(subprocess.CalledProcessError):read_signed(current,later,self.pub)
        (f/(A+".sig")).write_bytes(signed)
        self.signed(current,later,{E:alternate(later,E)})
        with self.assertRaises(ValueError):validate_checkout(current,baseline)

    def test_reject_wrong_progression_and_unpaired(self):
        old,new=manifest(52,B,A),manifest(53,C,B)
        for bad in [manifest(52,C,B),manifest(53,C,A),manifest(54,C,B),manifest(53,B,B)]:
            with self.assertRaises(ValueError):next_set(old,{},bad)
        with self.assertRaises(ValueError):alternate(new,"../"+A)
        with self.assertRaises(ValueError):alternate(new,C)
        entries=next_set(old,{},new)
        root=self.root/"current"
        self.signed(root,new,entries)
        (root/"ksd-transitions"/(A+".sig")).unlink()
        with self.assertRaises(ValueError):read_signed(root,new,self.pub)

if __name__=="__main__":
    unittest.main()
