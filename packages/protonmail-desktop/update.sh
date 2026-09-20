set -o errexit -o nounset -o pipefail

repo_root=$(git rev-parse --show-toplevel)
release_file="$repo_root/packages/protonmail-desktop/release.nix"
metadata_url="https://proton.me/download/mail/linux/version.json"
work_dir=$(mktemp -d)
trap 'rm -rf "$work_dir"' EXIT

curl --fail --silent --show-error --location "$metadata_url" --output "$work_dir/version.json"

release_json=$(jq --exit-status --compact-output '
  first(
    .Releases[]
    | select(.CategoryName == "Stable")
    | . as $release
    | $release.File[]
    | select(.Identifier | startswith(".deb"))
    | {
        version: $release.Version,
        url: .Url,
        sha512: .Sha512CheckSum
      }
  )
' "$work_dir/version.json")

version=$(jq --raw-output .version <<<"$release_json")
url=$(jq --raw-output .url <<<"$release_json")
proton_sha512=$(jq --raw-output .sha512 <<<"$release_json")
current_version=$(sed -n 's/^  version = "\([^"]*\)";/\1/p' "$release_file")
current_sha256=$(sed -n 's/^  sha256 = "\([^"]*\)";/\1/p' "$release_file")
current_proton_sha512=$(sed -n 's/^  protonSha512 = "\([^"]*\)";/\1/p' "$release_file")

if [[ "$version" == "$current_version" && "$proton_sha512" == "$current_proton_sha512" && "$current_sha256" != "sha256-AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=" ]]; then
  echo "Proton Mail is already current at $version."
  exit 0
fi

echo "Downloading Proton Mail $version from Proton..."
curl --fail --silent --show-error --location "$url" --output "$work_dir/proton-mail.deb"
echo "$proton_sha512  $work_dir/proton-mail.deb" | sha512sum --check --status
nix_sha256=$(nix hash file --type sha256 --sri "$work_dir/proton-mail.deb")

sed --in-place \
  -e "s|^  version = .*|  version = \"$version\";|" \
  -e "s|^  url = .*|  url = \"$url\";|" \
  -e "s|^  sha256 = .*|  sha256 = \"$nix_sha256\";|" \
  -e "s|^  protonSha512 = .*|  protonSha512 = \"$proton_sha512\";|" \
  "$release_file"

echo "Updated Proton Mail from $current_version to $version."
