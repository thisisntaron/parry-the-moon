#!/bin/bash
# Compiles the game logic for a normal computer and runs the bot tests.
set -e
cd "$(dirname "$0")"
gcc -std=c11 -Wall -Wextra -O1 -g -fsanitize=address,undefined -o /tmp/parry_host_test source/game.c test/host_test.c -lm
/tmp/parry_host_test
