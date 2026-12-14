--------------------------------------------------------------------------------
-- clangd — C and C++
--------------------------------------------------------------------------------
-- clangd is only as good as the compilation database it finds, and it builds a
-- background index only from compile_commands.json. Generate one:
--
--   CMake   cmake -B build -DCMAKE_EXPORT_COMPILE_COMMANDS=ON
--           ln -s build/compile_commands.json .      <- clangd searches PARENT
--                                                       directories, so a file
--                                                       left in build/ is missed
--   Make    bear -- make        (from clean; incremental builds miss files)
--   Meson   generated for you
--
-- compile_flags.txt works for a single-directory toy project and nothing more.
--
-- --query-driver asks the real compiler where its system headers are. Without
-- it, a GCC or cross-compiler project reports missing <stdio.h> and friends.
return {
  cmd = {
    "clangd",
    "--background-index",
    "--clang-tidy",
    "--header-insertion=iwyu",
    "--query-driver=/usr/bin/gcc,/usr/bin/g++,/usr/bin/arm-none-eabi-*",
  },
}
