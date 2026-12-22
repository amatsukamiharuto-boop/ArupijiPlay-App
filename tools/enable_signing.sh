#!/usr/bin/env bash
# Tanda tangan tetap untuk APK. Dipanggil workflow HANYA kalau 4 secret keystore terisi.
# Menulis keystore dan key.properties, lalu menambahkan blok signing ke build.gradle(.kts).
# Tanpa skrip ini build berjalan seperti biasa dengan debug key.
set -euo pipefail

: "${KEYSTORE_BASE64:?}" "${KEYSTORE_PASSWORD:?}" "${KEY_ALIAS:?}" "${KEY_PASSWORD:?}"

APP=android/app
if [ -f "$APP/build.gradle.kts" ]; then
  GRADLE="$APP/build.gradle.kts"
elif [ -f "$APP/build.gradle" ]; then
  GRADLE="$APP/build.gradle"
else
  echo "build.gradle tidak ditemukan di $APP" >&2
  exit 1
fi

echo "$KEYSTORE_BASE64" | base64 -d > "$APP/upload-keystore.jks"
{
  echo "storeFile=upload-keystore.jks"
  echo "storePassword=$KEYSTORE_PASSWORD"
  echo "keyAlias=$KEY_ALIAS"
  echo "keyPassword=$KEY_PASSWORD"
} > android/key.properties

# Catatan: di skrip Kotlin Gradle, kata "java" berarti ekstensi plugin Java, bukan paket Java.
# Karena itu file properties dibaca tanpa java.util dan java.io.
if ! grep -q "arupiji-signing" "$GRADLE"; then
  case "$GRADLE" in
    *.kts)
      cat >> "$GRADLE" <<'KTS'

// arupiji-signing
val arupijiKeyFile = rootProject.file("key.properties")
if (arupijiKeyFile.exists()) {
    val arupijiKey = arupijiKeyFile.readLines()
        .filter { it.contains("=") }
        .associate { it.substringBefore("=").trim() to it.substringAfter("=").trim() }
    android {
        signingConfigs {
            create("arupijiRelease") {
                storeFile = file(arupijiKey.getValue("storeFile"))
                storePassword = arupijiKey.getValue("storePassword")
                keyAlias = arupijiKey.getValue("keyAlias")
                keyPassword = arupijiKey.getValue("keyPassword")
            }
        }
        buildTypes {
            getByName("release") {
                signingConfig = signingConfigs.getByName("arupijiRelease")
            }
        }
    }
}
KTS
      ;;
    *)
      cat >> "$GRADLE" <<'GROOVY'

// arupiji-signing
def arupijiKeyFile = rootProject.file('key.properties')
if (arupijiKeyFile.exists()) {
    def arupijiKey = [:]
    arupijiKeyFile.eachLine { l ->
        if (l.contains('=')) {
            arupijiKey[l.substring(0, l.indexOf('=')).trim()] = l.substring(l.indexOf('=') + 1).trim()
        }
    }
    android {
        signingConfigs {
            arupijiRelease {
                storeFile file(arupijiKey['storeFile'])
                storePassword arupijiKey['storePassword']
                keyAlias arupijiKey['keyAlias']
                keyPassword arupijiKey['keyPassword']
            }
        }
        buildTypes {
            release {
                signingConfig signingConfigs.arupijiRelease
            }
        }
    }
}
GROOVY
      ;;
  esac
fi
echo "Tanda tangan tetap AKTIF: APK baru bisa menimpa versi sebelumnya."
