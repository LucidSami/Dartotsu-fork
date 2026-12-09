#include "my_application.h"

#include <cstdlib>
#include <limits.h>
#include <string>
#include <sys/stat.h>
#include <unistd.h>

namespace {

bool IsDirectory(const std::string& path) {
  struct stat st;
  return stat(path.c_str(), &st) == 0 && S_ISDIR(st.st_mode);
}

void ConfigureBundledWebKitEnvironment() {
  char exe_path[PATH_MAX];
  ssize_t len = readlink("/proc/self/exe", exe_path, sizeof(exe_path) - 1);
  if (len <= 0) {
    return;
  }
  exe_path[len] = '\0';

  std::string exe_dir(exe_path);
  std::size_t slash = exe_dir.find_last_of('/');
  if (slash == std::string::npos) {
    return;
  }
  exe_dir.resize(slash);

  std::string wpe_exec_dir = exe_dir + "/lib/wpe-webkit-2.0";
  if (IsDirectory(wpe_exec_dir)) {
    setenv("WEBKIT_EXEC_PATH", wpe_exec_dir.c_str(), 0);
    std::string injected_bundle_dir = wpe_exec_dir + "/injected-bundle";
    if (IsDirectory(injected_bundle_dir)) {
      setenv("WEBKIT_INJECTED_BUNDLE_PATH", injected_bundle_dir.c_str(), 0);
    }
    // Bubblewrap cannot bind-mount arbitrary portable extraction dirs under
    // $EXE_DIR/lib into a user-namespace rootfs, so disable WPE bwrap unless
    // explicitly overridden by the environment.
    setenv("WEBKIT_DISABLE_SANDBOX_THIS_IS_DANGEROUS", "1", 0);
  } else if (access("/usr/bin/bwrap", X_OK) != 0) {
    setenv("WEBKIT_DISABLE_SANDBOX_THIS_IS_DANGEROUS", "1", 0);
  }
}

}  // namespace

int main(int argc, char** argv) {
  ConfigureBundledWebKitEnvironment();
  g_autoptr(MyApplication) app = my_application_new();
  return g_application_run(G_APPLICATION(app), argc, argv);
}
