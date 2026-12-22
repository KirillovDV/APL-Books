#!/bin/sh
set -eu
if [ "$TEST_CASE" = aiinstalled ]; then
    # On Kindle, Assistant resolves its own metadata relative to the shared
    # program/data directory. Only that layout needs a writable copy of data.
    mkdir -p /tmp/koreader
    cd /tmp/koreader
    export KO_HOME=.
fi
mkdir -p "$KO_HOME/patches" "$KO_HOME/plugins" /tmp/Books
cp -R /fixtures/. /tmp/Books/
if [ -d /assistant ]; then
    cp -R /assistant "$KO_HOME/plugins/assistant.koplugin"
    if [ "$TEST_CASE" != aimissing ]; then
        cp /tests/assistantfixture.lua "$KO_HOME/plugins/assistant.koplugin/configuration.lua"
    fi
fi
if [ "$TEST_CASE" = dictionary ] || [ "$TEST_CASE" = aiword ] || [ "$TEST_CASE" = words ]; then
    mkdir -p "$KO_HOME/data"
    cp -R /fixtures/.formats/dict "$KO_HOME/data/"
fi
if [ "$TEST_CASE" = extension ]; then
    ln -s /tests/extension.koplugin "$KO_HOME/plugins/extension.koplugin"
fi
if [ "$TEST_CASE" = installed ] || [ "$TEST_CASE" = aiinstalled ]; then
    # Keep binaries on the verified read-only mount.
    mkdir -p /tmp/koreader/plugins
    for entry in /ko/*; do
        if [ "$entry" = /ko/data ] && [ "$TEST_CASE" = aiinstalled ]; then
            cp -R "$entry" /tmp/koreader/
        elif [ "$entry" != /ko/plugins ]; then
            ln -s "$entry" /tmp/koreader/
        fi
    done
    for entry in /ko/plugins/*; do ln -s "$entry" /tmp/koreader/plugins/; done
    cp -R /plugin /tmp/koreader/plugins/books.koplugin
    cd /tmp/koreader
else
    ln -s /plugin "$KO_HOME/plugins/books.koplugin"
fi
cp /tests/runner.lua "$KO_HOME/patches/2-books-tests.lua"
cp /tests/settings.lua "$KO_HOME/settings.reader.lua"
for module in /plugin/*.lua /plugin/books/*.lua; do
    if [ -e "$module" ]; then ./luajit -bl "$module" >/dev/null; fi
done
exec timeout 160 ./luajit reader.lua -d -v "/tmp/Books/${START_FILE}"
