# Neovim with plugins from nixpkgs (nothing downloads at runtime). Language
# servers come from each project's dev shell through direnv; projects add
# settings in a trusted .nvim.lua. See docs/neovim.md.
{ pkgs, ... }:
{
  # nvim is what gitconfig and the shells call; defaultEditor sets EDITOR/VISUAL
  programs.neovim = {
    enable = true;
    defaultEditor = true;
    viAlias = true;

    plugins = with pkgs.vimPlugins; [
      nvim-lspconfig # server definitions only (lsp/*.lua), enabled in init.lua
      conform-nvim # formatting: treefmt, else the language server
      nvim-lint # linters without a language server (markdownlint-cli2)
      nvim-treesitter.withAllGrammars
      blink-cmp
      friendly-snippets # snippets for blink.cmp
      fzf-lua
      gitsigns-nvim
      grug-far-nvim # project search and replace
      dropbar-nvim # breadcrumbs in the winbar
      nvim-treesitter-context # the enclosing function stays on top
      which-key-nvim
      direnv-vim # load the project's .envrc when nvim enters it
      mini-nvim # stylix's mini.base16 colors come from here too
      nvim-dap
      nvim-dap-view
      rustaceanvim # rust-analyzer with its client commands (code lenses, runnables)
      crates-nvim # Cargo.toml: versions inline, completion
      neotest
      nvim-nio # neotest's async library
      neogit # Git: status, stage, commit, branches, log, rebase, stash
      # its diff view (neogit's d, file history, conflicts); nixpkgs lists
      # nui.nvim as a dependency, which codediff no longer uses
      (codediff-nvim.overrideAttrs { dependencies = [ ]; })
      # C#: test runner and dotnet commands; its server comes from Nix
      # (extraPackages), so its self-install (`dotnet tool install -g
      # EasyDotnet` at startup and in `:Dotnet _server update`) and the
      # server's "update available" notice that points there are cut out.
      # --replace-fail: a plugin update that moves them breaks the build.
      (easy-dotnet-nvim.overrideAttrs {
        postPatch = ''
          substituteInPlace lua/easy-dotnet/init.lua \
            --replace-fail '  wrap(auto_install_easy_dotnet)()' ""
          substituteInPlace lua/easy-dotnet/commands.lua \
            --replace-fail 'local on_finished = job.register_job({ name = "Updating EasyDotnet"' \
            'do return logger.info("EasyDotnet comes from Nix: ~/.nix-config/pkgs/easydotnet") end
                  local on_finished = job.register_job({ name = "Updating EasyDotnet"'
          substituteInPlace lua/easy-dotnet/rpc/notification-handler.lua \
            --replace-fail 'logger.info(string.format("easy-dotnet-server %s update available' \
            'local _ = (string.format("easy-dotnet-server %s update available'
        '';
      })
    ];

    # Only on nvim's PATH and after it: a project's dev shell wins. Nix and
    # Lua are in every project (flake, .nvim.lua), the rest is for the pickers.
    extraPackages = with pkgs; [
      nixd
      nixfmt
      lua-language-server
      bash-language-server
      easydotnet # easy-dotnet.nvim's server (pkgs/easydotnet), on the project's dotnet
      shellcheck
      ripgrep
      fd
      fzf
      wl-clipboard
    ];

    initLua = ''
      vim.g.cheatsheet_start_file = '${./start.txt}'
      vim.g.cheatsheet_file = '${./cheatsheet.txt}'
    ''
    + builtins.readFile ./init.lua;
  };
}
