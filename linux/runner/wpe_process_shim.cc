#ifndef _GNU_SOURCE
#define _GNU_SOURCE
#endif

#include <dlfcn.h>
#include <gio/gio.h>
#include <limits.h>
#include <sys/stat.h>
#include <unistd.h>

#include <cstring>
#include <mutex>
#include <string>
#include <vector>

namespace {

bool PathExists(const std::string& path) {
  struct stat st;
  return stat(path.c_str(), &st) == 0;
}

bool DirectoryExists(const std::string& path) {
  struct stat st;
  return stat(path.c_str(), &st) == 0 && S_ISDIR(st.st_mode);
}

const std::string& GetBundledWpeDir() {
  static std::string dir;
  static std::once_flag once;
  std::call_once(once, []() {
    char exe_path[PATH_MAX];
    const ssize_t len = readlink("/proc/self/exe", exe_path, sizeof(exe_path) - 1);
    if (len <= 0) {
      return;
    }
    exe_path[len] = '\0';
    std::string candidate(exe_path);
    const std::size_t slash = candidate.find_last_of('/');
    if (slash == std::string::npos) {
      return;
    }
    candidate.resize(slash);
    candidate += "/lib/wpe-webkit-2.0";
    if (DirectoryExists(candidate)) {
      dir = candidate;
    }
  });
  return dir;
}

bool TryRewriteWpeArg(const std::string& bundled_dir,
                      const char* arg,
                      std::string* out) {
  if (arg == nullptr || bundled_dir.empty()) {
    return false;
  }

  static constexpr const char* kSystemPrefixes[] = {
      "/usr/lib/wpe-webkit-2.0",
      "/usr/libexec/wpe-webkit-2.0",
  };

  for (const char* prefix : kSystemPrefixes) {
    const std::size_t prefix_len = std::strlen(prefix);
    if (std::strcmp(arg, prefix) == 0) {
      *out = bundled_dir;
      return true;
    }
    if (std::strncmp(arg, prefix, prefix_len) == 0 && arg[prefix_len] == '/') {
      std::string rewritten = bundled_dir + (arg + prefix_len);
      if (PathExists(rewritten)) {
        *out = rewritten;
        return true;
      }
    }
  }
  return false;
}

using SpawnvFn = GSubprocess* (*)(GSubprocessLauncher*,
                                  const gchar* const*,
                                  GError**);

SpawnvFn ResolveRealSpawnv() {
  static SpawnvFn fn =
      reinterpret_cast<SpawnvFn>(dlsym(RTLD_NEXT, "g_subprocess_launcher_spawnv"));
  return fn;
}

}  // namespace

extern "C" __attribute__((visibility("default"))) GSubprocess*
g_subprocess_launcher_spawnv(GSubprocessLauncher* launcher,
                             const gchar* const* argv,
                             GError** error) {
  const SpawnvFn real_spawnv = ResolveRealSpawnv();
  if (real_spawnv == nullptr) {
    if (error != nullptr) {
      *error = g_error_new_literal(
          G_IO_ERROR,
          G_IO_ERROR_FAILED,
          "Failed to resolve real g_subprocess_launcher_spawnv");
    }
    return nullptr;
  }

  const std::string& bundled_dir = GetBundledWpeDir();
  if (argv == nullptr || bundled_dir.empty()) {
    return real_spawnv(launcher, argv, error);
  }

  bool any_rewritten = false;
  std::size_t argc = 0;
  while (argv[argc] != nullptr) {
    argc++;
  }

  std::vector<std::string> storage(argc);
  std::vector<const gchar*> rewritten_argv(argc + 1, nullptr);
  for (std::size_t i = 0; i < argc; i++) {
    if (TryRewriteWpeArg(bundled_dir, argv[i], &storage[i])) {
      rewritten_argv[i] = storage[i].c_str();
      any_rewritten = true;
    } else {
      rewritten_argv[i] = argv[i];
    }
  }

  if (!any_rewritten) {
    return real_spawnv(launcher, argv, error);
  }

  return real_spawnv(launcher, rewritten_argv.data(), error);
}
