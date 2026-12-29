import java.io.OutputStream;
import java.security.MessageDigest;
import java.security.cert.X509Certificate;
import java.util.HexFormat;
import java.util.HashSet;
import java.util.jar.JarFile;

// Verify the exact artifact before upload, including entries added after signing.
class VerifyBundle {
    public static void main(String[] args) throws Exception {
        var pin = System.getenv().getOrDefault("UPLOAD_CERT_SHA256", "").replace(":", "").strip();
        if (!pin.matches("[0-9a-fA-F]{64}")) throw new SecurityException("Invalid upload certificate configuration");
        var names = new HashSet<String>();
        try (var jar = new JarFile(args[0], true)) {
            var entries = jar.entries();
            while (entries.hasMoreElements()) {
                var entry = entries.nextElement();
                var name = entry.getName();
                if (!names.add(name)) throw new SecurityException("Duplicate bundle entry");
                if (entry.isDirectory() || name.matches("(?i)META-INF/(MANIFEST[.]MF|[^/]+[.](SF|RSA|DSA|EC))")) continue;
                try (var input = jar.getInputStream(entry)) { input.transferTo(OutputStream.nullOutputStream()); }
                var signers = entry.getCodeSigners();
                if (signers == null || signers.length != 1) throw new SecurityException("Unsigned or ambiguous entry");
                var cert = (X509Certificate)signers[0].getSignerCertPath().getCertificates().get(0);
                cert.checkValidity();
                var hash = MessageDigest.getInstance("SHA-256").digest(cert.getEncoded());
                if (!pin.equalsIgnoreCase(HexFormat.of().formatHex(hash))) throw new SecurityException("Unexpected signer");
            }
        }
        if (!names.contains("BundleConfig.pb") || !names.contains("base/manifest/AndroidManifest.xml"))
            throw new SecurityException("Missing bundle metadata");
    }
}
