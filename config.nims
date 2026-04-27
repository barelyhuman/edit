## config.nims — build configuration

when defined(macosx):
  switch("define", "nimxAvoidSDL")
  switch("passL", "-framework AppKit")
  switch("passL", "-framework OpenGL")
  switch("passL", "-framework CoreVideo")

switch("threads", "on")
