#!/bin/sh
# Checks scripts/install-linux.sh with stand-ins for what it calls: it installs nothing and stays offline.
set -eu
cd "$(dirname "$0")/../.."
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT
FAILED=0
mkdir "$T/files" "$T/bloodcast-1.2.3-linux-x86_64"
printf '#!/bin/sh\necho home >> "$LOG"\n' > "$T/bloodcast-1.2.3-linux-x86_64/install.sh"
chmod +x "$T/bloodcast-1.2.3-linux-x86_64/install.sh"
tar -C "$T" -czf "$T/files/bloodcast-1.2.3-linux-x86_64.tar.gz" bloodcast-1.2.3-linux-x86_64
touch "$T/files/bloodcast-1.2.3-linux-x86_64.deb" "$T/files/bloodcast-1.2.3-linux-x86_64.rpm"

# run NAME EXPECTED TOOL...: what it does on a system that has these tools.
run() {
    NAME=$1 WANT=$2
    shift 2
    rm -rf "$T/bin" "$T/log" "$T/home/.local"
    mkdir -p "$T/bin" "$T/home"
    [ -z "${MINE:-}" ] || { mkdir -p "$T/home/.local/bin"; printf '#!/bin/sh\n' > "$T/home/.local/bin/bloodcast"; chmod +x "$T/home/.local/bin/bloodcast"; }
    printf '#!/bin/sh\n[ "$1" = -m ] && echo %s || echo Linux\n' "${ON:-x86_64}" > "$T/bin/uname"
    # What GitHub answers, and what it was asked for.
    cat > "$T/bin/curl" <<'CURL'
#!/bin/sh
case "$*" in
    *latest*) echo https://github.com/ChloeVPin/Bloodcast/releases/tag/v1.2.3 ;;
    *) for A; do OUT=$URL URL=$A; done; echo "get ${URL##*/download/}" >> "$LOG"; cp "$FILES/${URL##*/}" "$OUT" ;;
esac
CURL
    for TOOL; do printf '#!/bin/sh\nfor A; do [ ! -f "$A" ] || A=FILE.${A##*.}; W="${W:-} $A"; done; echo "%s$W" >> "$LOG"\n' "$TOOL" > "$T/bin/$TOOL"; done
    printf '#!/bin/sh\n[ -z "${REFUSED:-}" ] || exit 1\n[ "$1" != -n ] || exit 0\n[ "$1" = true ] || exec "$@"\n' > "$T/bin/sudo"
    chmod +x "$T"/bin/*
    GOT=$(HOME=$T/home LOG=$T/log FILES=$T/files URL='' PATH=$T/bin:/usr/bin:/bin sh scripts/install-linux.sh 2>&1 > /dev/null || true; cat "$T/log" 2> /dev/null || true)
    if [ "$(echo "$GOT" | tr '\n' ';')" = "$WANT" ]; then echo "ok    the Linux installer: $NAME"
    else echo "FAIL  the Linux installer: $NAME: $GOT"; FAILED=1; fi
}

run "a .deb where there is apt" "get v1.2.3/bloodcast-1.2.3-linux-x86_64.deb;apt-get install -y FILE.deb;" apt-get
run "an .rpm where there is dnf" "get v1.2.3/bloodcast-1.2.3-linux-x86_64.rpm;dnf install -y FILE.rpm;" dnf
run "into the home folder anywhere else" "get v1.2.3/bloodcast-1.2.3-linux-x86_64.tar.gz;home;"
run "and where the system itself is not to be changed" "get v1.2.3/bloodcast-1.2.3-linux-x86_64.tar.gz;home;" rpm-ostree dnf
MINE=1
run "it stays in the home folder once it is there" "get v1.2.3/bloodcast-1.2.3-linux-x86_64.tar.gz;home;" apt-get
MINE=
export REFUSED=1
run "without the password it goes there too" "get v1.2.3/bloodcast-1.2.3-linux-x86_64.tar.gz;home;" apt-get
unset REFUSED
ON=riscv64
run "it says when there is none for a computer" "There is no Bloodcast for riscv64 yet, only for x86_64 and aarch64.;" apt-get
exit $FAILED
