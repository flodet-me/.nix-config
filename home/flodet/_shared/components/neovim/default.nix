# Neovim with plugins from nixpkgs (nothing downloads at runtime). Language
# servers come from each project's dev shell through direnv; projects add
# settings and their language plugins (NVIM_PROJECT_PACKS) in a trusted
# .nvim.lua. See docs/neovim.md.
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
      neotest # tests; a project's .nvim.lua adds its adapters (setup_project)
      nvim-nio # neotest's async library
      plenary-nvim # neotest's and neogit's library; packs rely on it too
      neogit # Git: status, stage, commit, branches, log, rebase, stash
      # its diff view (neogit's d, file history, conflicts); nixpkgs lists
      # nui.nvim as a dependency, which codediff no longer uses
      (codediff-nvim.overrideAttrs { dependencies = [ ]; })
    ];

    # Only on nvim's PATH and after it: a project's dev shell wins. Nix and
    # Lua are in every project (flake, .nvim.lua), the rest is for the pickers.
    extraPackages = with pkgs; [
      nixd
      nixfmt
      lua-language-server
      bash-language-server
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
