# Makes the two keys that can open every secret. Run once.
#
# master    stays in ~/core, locked with a passphrase
# recovery  is shown once, to save in Bitwarden, for when the master key is lost

if [ -e ~/core/master.key ] || [ -e keys/master.pub ]; then
  echo "There already is a master key."
  exit 1
fi
[ -f flake.nix ] || {
  echo "Run this in the dotfiles folder."
  exit 1
}

mkdir -p keys ~/core
chmod 700 ~/core

echo "Choose a passphrase for the master key, and save it in Bitwarden."
master=$(age-keygen -pq 2>/dev/null)
age -p -o ~/core/master.key <<<"$master"
age-keygen -y <<<"$master" >keys/master.pub

recovery=$(age-keygen -pq 2>/dev/null)
age-keygen -y <<<"$recovery" >keys/recovery.pub

echo
echo "Save this recovery key in Bitwarden. It isn't stored anywhere else:"
echo
grep AGE-SECRET-KEY <<<"$recovery"
echo
read -r -p "Press Enter once it's saved, to clear the screen. "
clear
