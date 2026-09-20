set -o errexit -o nounset -o pipefail

readonly proton_fingerprint="D51E64D3E63EDC3EEF7864CEE2C75D68E6234B07"
repo_root=$(git rev-parse --show-toplevel)
release_file="$repo_root/packages/protonmail-bridge/release.nix"
metadata_url="https://api.github.com/repos/ProtonMail/proton-bridge/releases/latest"
work_dir=$(mktemp -d)
trap 'rm -rf "$work_dir"' EXIT

curl --fail --silent --show-error --location "$metadata_url" --output "$work_dir/release.json"

version=$(jq --exit-status --raw-output '.tag_name | sub("^v"; "")' "$work_dir/release.json")
asset_prefix="protonmail-bridge_${version}-1_amd64.deb"
url=$(jq --exit-status --raw-output --arg name "$asset_prefix" \
  '.assets[] | select(.name == $name) | .browser_download_url' "$work_dir/release.json")
signature_url=$(jq --exit-status --raw-output --arg name "$asset_prefix.sig" \
  '.assets[] | select(.name == $name) | .browser_download_url' "$work_dir/release.json")
key_url=$(jq --exit-status --raw-output \
  '.assets[] | select(.name == "bridge_pubkey.gpg") | .browser_download_url' "$work_dir/release.json")
current_version=$(sed -n 's/^  version = "\([^"]*\)";/\1/p' "$release_file")

if [[ "$version" == "$current_version" ]]; then
  echo "Proton Mail Bridge is already current at $version."
  exit 0
fi

echo "Downloading Proton Mail Bridge $version from Proton's official release..."
curl --fail --silent --show-error --location "$url" --output "$work_dir/bridge.deb"
curl --fail --silent --show-error --location "$signature_url" --output "$work_dir/bridge.deb.sig"
curl --fail --silent --show-error --location "$key_url" --output "$work_dir/bridge_pubkey.gpg"

export GNUPGHOME="$work_dir/gnupg"
mkdir -m 700 "$GNUPGHOME"
fingerprint=$(gpg --batch --show-keys --with-colons "$work_dir/bridge_pubkey.gpg" \
  | awk -F: '$1 == "fpr" { print $10; exit }')
if [[ "$fingerprint" != "$proton_fingerprint" ]]; then
  echo "Refusing update: Proton signing-key fingerprint changed to $fingerprint." >&2
  exit 1
fi
gpg --batch --quiet --import "$work_dir/bridge_pubkey.gpg"
gpg --batch --verify "$work_dir/bridge.deb.sig" "$work_dir/bridge.deb"

sha256=$(nix hash file --type sha256 --sri "$work_dir/bridge.deb")
signature_sha256=$(nix hash file --type sha256 --sri "$work_dir/bridge.deb.sig")
key_sha256=$(nix hash file --type sha256 --sri "$work_dir/bridge_pubkey.gpg")

sed --in-place \
  -e "s|^  version = .*|  version = \"$version\";|" \
  -e "s|^  url = .*|  url = \"$url\";|" \
  -e "s|^  sha256 = .*|  sha256 = \"$sha256\";|" \
  -e "s|^  signatureUrl = .*|  signatureUrl = \"$signature_url\";|" \
  -e "s|^  signatureSha256 = .*|  signatureSha256 = \"$signature_sha256\";|" \
  -e "s|^  keyUrl = .*|  keyUrl = \"$key_url\";|" \
  -e "s|^  keySha256 = .*|  keySha256 = \"$key_sha256\";|" \
  "$release_file"

echo "Updated Proton Mail Bridge from $current_version to $version."
