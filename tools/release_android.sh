#!/bin/bash
# The signed AAB for Google Play, in build/loja/trampo.aab. The upload key lives in
# ~/keys, outside the project; it is created on the first run and its password is
# typed here, never saved. Keep a copy of the key and of the password.
set -eu
cd "$(dirname "$0")/.."
KEY="$HOME/keys/trampo-upload.jks"
ALIAS="trampo-upload"
KEYTOOL="$HOME/Library/Java/JavaVirtualMachines/jdk-17.0.20.1+1/Contents/Home/bin/keytool"
[ -x "$KEYTOOL" ] || KEYTOOL=keytool
T="$HOME/Library/Application Support/Godot/export_templates/4.8.stable"
if [ ! -f android/.build_version ]; then
	[ -f "$T/android_source.zip" ] || { echo "Faltam os modelos de Android do Godot 4.8 em $T"; exit 1; }
	mkdir -p android/build
	unzip -qo "$T/android_source.zip" -d android/build
	echo 4.8.stable > android/.build_version
	touch android/build/.gdignore
fi
read -rsp "Senha da chave de upload (mínimo 6 caracteres): " PASS; echo
if [ ! -f "$KEY" ]; then
	read -rsp "Chave nova. Repita a senha: " AGAIN; echo
	[ "$PASS" = "$AGAIN" ] || { echo "As senhas não são iguais."; exit 1; }
	mkdir -p "$HOME/keys"
	PASS="$PASS" "$KEYTOOL" -genkeypair -keystore "$KEY" -alias "$ALIAS" -keyalg RSA -keysize 2048 \
		-validity 10000 -dname "CN=Aliens Syndicate, O=Aliens Syndicate" -storepass:env PASS -keypass:env PASS
fi
mkdir -p build/loja && touch build/loja/.gdignore
GODOT_ANDROID_KEYSTORE_RELEASE_PATH="$KEY" GODOT_ANDROID_KEYSTORE_RELEASE_USER="$ALIAS" \
GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD="$PASS" \
	tools/godot --headless --export-release "Android Loja" build/loja/trampo.aab
ls -lh build/loja/trampo.aab
