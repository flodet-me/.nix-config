# EasyDotnet, the server easy-dotnet.nvim talks to (docs/neovim.md), from
# NuGet instead of `dotnet tool install -g`. It runs on the dotnet of the
# project's dev shell (useDotnetFromEnv: MSBuild and the test platforms come
# from that SDK), else on the .NET 10 runtime; rollForward = LatestMajor in
# its runtimeconfig lets the net8.0 tool run on newer runtimes.
{
  lib,
  buildDotnetGlobalTool,
  dotnetCorePackages,
}:
buildDotnetGlobalTool {
  pname = "easydotnet";
  nugetName = "EasyDotnet";
  # the release before easy-dotnet-nvim's locked commit (2026-11-09)
  version = "3.4.36";
  nugetHash = "sha256-1aNMTxc+7cxZEJHyQUIYGTHP3zZtnQ+fdcjKXjsFLa8=";
  executables = "dotnet-easydotnet";
  dotnet-sdk = dotnetCorePackages.sdk_10_0;
  dotnet-runtime = dotnetCorePackages.runtime_10_0;
  # the tool runs from its unpacked files; the package's two copies of the
  # .nupkg are 330 MB nothing reads
  postInstall = "find $out -name '*.nupkg' -delete";

  meta = {
    description = "Server for easy-dotnet.nvim (test runner, project and solution commands)";
    homepage = "https://github.com/GustavEikaas/easy-dotnet.nvim";
    license = lib.licenses.mit;
    mainProgram = "dotnet-easydotnet";
    platforms = lib.platforms.linux;
  };
}
