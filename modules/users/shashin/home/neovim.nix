{
  flake.modules.homeManager.shashin =
    { pkgs, ... }:

# Plugins normally come from pkgs.vimPlugins.<name> (nixpkgs' curated,
# auto-generated plugin set). If something isn't packaged there yet, package
# it inline instead of waiting for it to be added upstream:
#
#   pkgs.vimUtils.buildVimPlugin {
#     pname = "some-plugin";
#     version = "unstable-2026-01-01";
#     src = pkgs.fetchFromGitHub {
#       owner = "someone";
#       repo = "some-plugin.nvim";
#       rev = "abc123...";
#       hash = "sha256-...";  # nix tells you the right value on first build
#     };
#   }
#
# That derivation drops straight into the `plugins` list below, bare or
# wrapped in { plugin = ...; config = "..."; type = "lua"; }, same as any
# pkgs.vimPlugins entry. Works for both vimscript and Lua plugins.
#
# Updating a plugin:
# - pkgs.vimPlugins.<name> entries: there's no per-plugin update — the
#   version is whatever's pinned by your `nixpkgs` flake input. Bump it with
#   `nix flake update nixpkgs` (or `nix flake lock --update-input nixpkgs`)
#   from nixos-config's root, then rebuild. Note this updates every package
#   pinned to that input, not just this one plugin — there's no flake-style
#   `follows` mechanism for a single attribute inside one nixpkgs checkout.
# - buildVimPlugin entries above: bump `rev` to the commit you want, then
#   set `hash` to an obviously-wrong placeholder (e.g. "") and rebuild —
#   Nix's error message reports the correct hash to paste in. `nix-prefetch-github
#   owner repo --rev <rev>` gets you the same hash without the fail-first step.
{
  # Noctalia community template: it writes the generated colors to
  # ~/.config/nvim/lua/matugen.lua (left unmanaged here, since Noctalia
  # overwrites it at runtime whenever the color scheme changes) using this
  # template as input, then signals nvim to reload. See
  # https://docs.noctalia.dev/noctalia/templates/community/neovim/
  #
  # Also requires enabling Settings -> Color Scheme -> Templates -> Advanced
  # -> "Enable User Templates" in Noctalia itself (that toggle lives in
  # Noctalia's own self-managed settings.toml, not here). Without it (e.g.
  # before Noctalia has ever run the template), nvim just falls back to
  # base16-colorscheme's built-in 'schemer-dark' default — see the
  # base16-nvim plugin entry below.
  xdg.configFile."nvim/lua/matugen-template.lua".text = ''
    local M = {}

    function M.setup()
      require('base16-colorscheme').setup({
        -- Background tones
        base00 = '{{colors.surface.default.hex}}',
        base01 = '{{colors.surface_container.default.hex}}',
        base02 = '{{colors.surface_container_high.default.hex}}',
        base03 = '{{colors.outline.default.hex}}',
        -- Foreground tones
        base04 = '{{colors.on_surface_variant.default.hex}}',
        base05 = '{{colors.on_surface.default.hex}}',
        base06 = '{{colors.on_surface.default.hex}}',
        base07 = '{{colors.on_background.default.hex}}',
        -- Accent colors
        base08 = '{{colors.error.default.hex}}',
        base09 = '{{colors.tertiary.default.hex}}',
        base0A = '{{colors.secondary.default.hex}}',
        base0B = '{{colors.primary.default.hex}}',
        base0C = '{{colors.tertiary_fixed_dim.default.hex}}',
        base0D = '{{colors.primary_fixed_dim.default.hex}}',
        base0E = '{{colors.secondary_fixed_dim.default.hex}}',
        base0F = '{{colors.error_container.default.hex}}',
      })

      -- lualine bakes resolved colors into its own highlight groups at
      -- setup() time rather than linking to base16-colorscheme's live, so
      -- it has to be re-invoked here on every reload to pick up new colors
      -- (see the matching lualine-nvim entry in neovim.nix for the
      -- corresponding initial setup() call).
      local lualine_ok, lualine = pcall(require, 'lualine')
      if lualine_ok then
        lualine.setup({
          options = { theme = 'base16' },
          sections = { lualine_c = { { 'filename', path = 1 } } },
        })
      end
    end

    -- Register a signal handler for SIGUSR1 (matugen updates)
    local signal = vim.uv.new_signal()
    signal:start(
      'sigusr1',
      vim.schedule_wrap(function()
        package.loaded['matugen'] = nil
        require('matugen').setup()
      end)
    )

    return M
  '';

  # Noctalia v5 nests user templates under theme.templates.user.<id> (v4 used
  # a bare [templates.<id>] table at the file root, which this version's
  # parser rejects with a "templates: unknown section" warning).
  xdg.configFile."noctalia/user-templates.toml".text = ''
    [theme.templates.user.nvim-base16]
    input_path = "~/.config/nvim/lua/matugen-template.lua"
    output_path = "~/.config/nvim/lua/matugen.lua"
    post_hook = 'pkill -SIGUSR1 nvim'
  '';

  # ── Code navigation cheat sheet ────────────────────────────────────────
  #
  # LSP (active once a server attaches; :checkhealth vim.lsp to debug)
  #   gd / gD        go to definition / declaration
  #   grt            go to type definition
  #   gri            go to implementation
  #   grr            list references (quickfix)
  #   gO             list symbols in this file
  #   K              hover docs / type info (K again to enter the popup)
  #   <C-s>          signature help (insert mode)
  #   grn            rename symbol across the project
  #   gra            code action (fixes, imports, refactors)
  #   <C-]>          go to definition via the tag stack; <C-t> pops back
  #
  # Diagnostics
  #   ]d / [d        next / previous diagnostic
  #   ]D / [D        last / first diagnostic in the buffer
  #   <C-w>d         show diagnostic under cursor in a popup
  #
  # Jumping back and forth
  #   <C-o> / <C-i>  older / newer position in the jump list (:jumps)
  #   ``             toggle between current and last jump position
  #   g; / g,        older / newer position in the change list
  #   `.             last change in this buffer
  #   ma / `a        set mark a / jump to it (A-Z marks work across files)
  #
  # Moving through code
  #   %              matching bracket / paren / brace
  #   [( ]) [{ ]}    enclosing unmatched paren / brace
  #   * / #          search word under cursor forward / backward
  #   gf             open the file path under cursor
  #
  # Quickfix list (references, grep results, compiler errors)
  #   ]q / [q        next / previous entry
  #   :copen         open the list; <CR> jumps to an entry; :cclose closes
  #
  # Treesitter
  #   an / in        (visual) grow selection to parent / shrink to child node
  #   ]n / [n        (visual) select next / previous sibling node
  #   dan, yan, can  delete / yank / change the enclosing node
  #   :InspectTree   show the syntax tree of the buffer
  #   :Inspect       show highlight groups under cursor
  #
  # Folding (treesitter-based, all open on load)
  #   za             toggle fold under cursor
  #   zc / zo        close / open fold;  zC / zO  recursively
  #   zM / zR        close / open all folds
  #   zm / zr        fold one level more / less, file-wide
  #   zj / zk        next / previous fold
  #   [z / ]z        start / end of current open fold
  #
  # Files, buffers, windows
  #   <leader>ff     find files            <leader>fg  live grep
  #   <leader>fb     list buffers          <leader>fh  help tags
  #   <C-n>          toggle file tree      <leader>bd  close buffer
  #   <C-^>          alternate (previous) buffer
  #   <C-w>v / <C-w>s   vertical / horizontal split
  #   <C-w>h/j/k/l   move between windows
  #   <C-w>]         go to definition in a new split
  #
  # Sessions (a bare `nvim` restores the directory's last session)
  #   <leader>qs     restore this directory's session
  #   <leader>qS     pick a session to restore
  #   <leader>qd     don't save a session on exit
  # ───────────────────────────────────────────────────────────────────────

  programs.neovim = {
    enable = true;

    extraPackages = with pkgs; [
      ripgrep # backs telescope's live_grep
      imagemagick # backs snacks.image's conversion of everything but PNG

      # Language servers, enabled in the nvim-lspconfig entry below.
      nixd
      clang-tools # clangd (C, C++)
      rust-analyzer
      pyright
      jdt-language-server # jdtls (Java)
    ];

    initLua = ''
      vim.cmd("set expandtab")
      vim.cmd("set tabstop=2")
      vim.cmd("set softtabstop=2")
      vim.cmd("set shiftwidth=2")
      vim.cmd("set rnu")
      vim.cmd("set nu")
      vim.cmd("set nocompatible")
      vim.cmd("set showmatch")
      vim.cmd("set ignorecase")
      vim.cmd("set mouse=v")
      vim.cmd("set hlsearch")
      vim.cmd("set incsearch")
      vim.cmd("set wildmode=longest,list")
      vim.cmd("set cc=80")
      vim.cmd("set autoread")

      vim.opt.mouse = "a"

      vim.g.mapleader = " "
      vim.g.maplocalleader = "\\"
    '';

    plugins = with pkgs.vimPlugins; [
      {
        plugin = base16-nvim;
        type = "lua";
        config = ''
          -- Listed first so base16-colorscheme's groups (Normal, Directory,
          -- etc.) are already resolved by the time later plugins in this
          -- list (lualine, neo-tree) initialize their own theming off them.
          -- Bare setup() with no args defaults to the 'schemer-dark'
          -- built-in palette, so there's always a sane look even before
          -- Noctalia has ever generated real colors; matugen's setup (if
          -- available) immediately overrides it with the live palette.
          require('base16-colorscheme').setup()

          local ok, matugen = pcall(require, 'matugen')
          if ok then pcall(matugen.setup) end
        '';
      }

      nvim-web-devicons

      {
        plugin = lualine-nvim;
        type = "lua";
        config = ''
          -- 'base16' is lualine's bundled theme that reads colors off
          -- base16-colorscheme's table (see the base16-nvim entry above,
          -- which runs first). It resolves once here at setup() time —
          -- matugen re-invokes this same call on every live color reload
          -- (see matugen-template.lua below) so lualine keeps following
          -- along; it doesn't update on its own the way a normal highlight
          -- link would.
          require('lualine').setup({
            options = { theme = 'base16' },
            sections = { lualine_c = { { 'filename', path = 1 } } },
          })
        '';
      }

      plenary-nvim
      nui-nvim

      {
        plugin = neo-tree-nvim;
        type = "lua";
        config = ''
          vim.keymap.set('n', '<C-n>', ':Neotree filesystem toggle left<CR>')

          require('neo-tree').setup({
            commands = {
              -- Same as the default "open" command, but returns focus to the
              -- neo-tree window afterward instead of following the cursor
              -- into the newly opened buffer -- for skimming down the tree
              -- and peeking at each file's contents without a manual <C-w>h
              -- round trip after every file.
              open_and_stay = function(state)
                local tree_winid = state.winid
                require('neo-tree.sources.' .. state.name .. '.commands').open(state)
                if tree_winid and vim.api.nvim_win_is_valid(tree_winid) then
                  vim.api.nvim_set_current_win(tree_winid)
                end
              end,
            },
            window = {
              mappings = {
                ['<S-CR>'] = 'open_and_stay',
              },
            },
          })

          -- Quit nvim if neo-tree is the last window left open, instead of
          -- leaving a sidebar-only session behind after closing the last file.
          vim.api.nvim_create_autocmd('QuitPre', {
            callback = function()
              local tree_wins = {}
              local floating_wins = {}
              local wins = vim.api.nvim_list_wins()
              for _, w in ipairs(wins) do
                local bufname = vim.api.nvim_buf_get_name(vim.api.nvim_win_get_buf(w))
                if bufname:match("neo%-tree") ~= nil then
                  table.insert(tree_wins, w)
                end
                if vim.api.nvim_win_get_config(w).relative ~= "" then
                  table.insert(floating_wins, w)
                end
              end
              if 1 == #wins - #floating_wins - #tree_wins then
                for _, w in ipairs(tree_wins) do
                  vim.api.nvim_win_close(w, true)
                end
              end
            end,
          })
        '';
      }

      telescope-fzf-native-nvim

      {
        plugin = telescope-nvim;
        type = "lua";
        config = ''
          local telescope = require('telescope')
          local builtin = require('telescope.builtin')

          telescope.setup({
            defaults = {},
            pickers = {
              find_files = {
                hidden = true,
                no_ignore = true,
                follow = true,
              },
            },
          })

          vim.keymap.set('n', '<leader>ff', builtin.find_files, { desc = 'Telescope find files' })
          vim.keymap.set('n', '<leader>fg', builtin.live_grep, { desc = 'Telescope live grep' })
          vim.keymap.set('n', '<leader>fb', builtin.buffers, { desc = 'Telescope buffers' })
          vim.keymap.set('n', '<leader>fh', builtin.help_tags, { desc = 'Telescope help tags' })
        '';
      }

      # nvim-treesitter's "main" branch (current upstream default, and what
      # nixpkgs packages) dropped the old ensure_installed/highlight.enable
      # setup and doesn't auto-start anything — and its withPlugins bundling
      # helper is broken for this branch (builds fine, silently ships zero
      # parsers, confirmed by building it and finding no parser/ dir at all).
      # The working approach: pull the compiled grammar in separately from
      # nvim-treesitter-parsers (nixpkgs' per-language grammar packages,
      # ABI-matched to this nvim-treesitter version) and start Treesitter
      # per-filetype yourself, per nvim-treesitter's own README.
      # lua isn't listed below on purpose: Neovim core bundles the lua
      # grammar itself and ftplugin/lua.lua already calls
      # vim.treesitter.start() automatically — nothing to add for it.
      nvim-treesitter-parsers.nix
      nvim-treesitter-parsers.java
      nvim-treesitter-parsers.c
      nvim-treesitter-parsers.cpp
      nvim-treesitter-parsers.rust
      nvim-treesitter-parsers.python

      {
        plugin = nvim-treesitter;
        type = "lua";
        config = ''
          -- The plugin keeps queries/ftplugin/syntax nested under runtime/
          -- rather than at the package root, so home-manager's plugin
          -- linking (which only exposes the top level) never surfaces
          -- queries/<lang>/highlights.scm on its own — highlighting then
          -- silently attaches with zero captures, no error anywhere.
          -- Confirmed with a headless nvim test before/after this line.
          vim.opt.rtp:append("${nvim-treesitter}/runtime")

          -- C already gets highlighting (syntax/c.vim) and indentation
          -- (indent/c.vim, i.e. 'cindent') from Neovim core without any of
          -- this — it's included here anyway for parity with cpp, since
          -- switching it to Treesitter overrides both of those with the
          -- structural versions. cindent is mature; Treesitter's indent
          -- module is upstream-labeled experimental, so if C's indent ever
          -- feels worse than before this is the line to remove.
          vim.api.nvim_create_autocmd('FileType', {
            pattern = { 'nix', 'java', 'c', 'cpp', 'rust', 'python' },
            callback = function()
              vim.treesitter.start()
              vim.bo.indentexpr = "v:lua.require'nvim-treesitter'.indentexpr()"
            end,
          })

          -- Treesitter folding. Covers the six languages above plus lua and
          -- markdown, whose parsers ship with Neovim core (markdown folds by
          -- heading). foldlevelstart=99 opens every file fully unfolded.
          vim.o.foldlevelstart = 99
          vim.api.nvim_create_autocmd('FileType', {
            pattern = { 'nix', 'java', 'c', 'cpp', 'rust', 'python', 'lua', 'markdown' },
            callback = function()
              vim.wo[0][0].foldmethod = 'expr'
              vim.wo[0][0].foldexpr = 'v:lua.vim.treesitter.foldexpr()'
            end,
          })
        '';
      }

      {
        plugin = nvim-lspconfig;
        type = "lua";
        config = ''
          -- nvim-lspconfig only contributes the lsp/<server>.lua defaults
          -- (cmd, filetypes, root markers); vim.lsp.enable starts each
          -- server when a matching filetype opens. The binaries come from
          -- extraPackages above.
          vim.lsp.enable({ 'nixd', 'clangd', 'rust_analyzer', 'pyright', 'jdtls' })

          -- Neovim maps K (hover), grn, gra, grr, gri, grt and gO itself
          -- when a server attaches; gd/gD keep their non-LSP text-search
          -- meaning unless remapped here.
          vim.api.nvim_create_autocmd('LspAttach', {
            callback = function(args)
              local opts = function(desc) return { buffer = args.buf, desc = desc } end
              vim.keymap.set('n', 'gd', vim.lsp.buf.definition, opts('LSP definition'))
              vim.keymap.set('n', 'gD', vim.lsp.buf.declaration, opts('LSP declaration'))
            end,
          })
        '';
      }

      {
        plugin = bufdelete-nvim;
        type = "lua";
        config = ''
          -- :Bdelete / <leader>bd close the current buffer without collapsing
          -- the window (unlike :bw, which hands the freed space to whatever
          -- window is left — e.g. neo-tree filling the screen).
          vim.keymap.set('n', '<leader>bd', ':Bdelete<CR>', { desc = 'Delete buffer, keep window' })
        '';
      }

      {
        plugin = persistence-nvim;
        type = "lua";
        config = ''
          -- Per-directory sessions: a bare `nvim` reopens the buffers,
          -- splits, tabs and cursor positions that were open the last time
          -- nvim exited in that directory. Sessions live in
          -- ~/.local/state/nvim/sessions/, one per directory and git branch
          -- (a branch without its own session falls back to the
          -- directory's).
          --
          -- 'blank' and 'terminal' are left out of the defaults so special
          -- windows (neo-tree, terminals) are dropped rather than coming
          -- back as empty splits.
          vim.opt.sessionoptions = { 'buffers', 'curdir', 'folds', 'help', 'tabpages', 'winsize' }

          local persistence = require('persistence')
          persistence.setup()

          -- Opening a project means a bare `nvim` or a single directory
          -- argument (`nvim .`, `nvim ~/src/foo`). With file arguments or
          -- piped stdin (`nvim file`, git commit, `... | nvim`) nothing is
          -- restored and saving is switched off, so a one-off edit never
          -- overwrites the directory's session.
          local dir = nil
          if vim.fn.argc() == 1 and vim.fn.isdirectory(vim.fn.argv(0)) == 1 then
            dir = vim.fn.fnamemodify(vim.fn.argv(0), ':p')
          end
          local project = vim.fn.argc() == 0 or dir ~= nil
          if not project then persistence.stop() end
          vim.api.nvim_create_autocmd('StdinReadPre', {
            callback = function()
              project = false
              persistence.stop()
            end,
          })
          vim.api.nvim_create_autocmd('VimEnter', {
            -- nested, so FileType/LSP autocmds fire for the restored buffers
            nested = true,
            callback = function()
              if not project then return end
              if not dir then
                persistence.load()
                return
              end
              -- Sessions are keyed by the working directory, so the
              -- directory given on the command line becomes it. The
              -- argument list is cleared to keep it out of the session.
              vim.cmd.cd(vim.fn.fnameescape(dir))
              vim.cmd('silent! %argdelete')
              -- neo-tree takes over the directory buffer in a scheduled
              -- callback, swapping an empty buffer into the window. The
              -- session has to load after that or it gets swapped out too,
              -- hence the schedule. The tree is closed first so the session
              -- loads into an ordinary window, then shown again in the
              -- sidebar without taking focus.
              vim.schedule(function()
                vim.cmd('silent! Neotree close')
                persistence.load()
                if vim.v.this_session ~= "" then
                  vim.cmd('Neotree filesystem show left')
                end
              end)
            end,
          })

          vim.keymap.set('n', '<leader>qs', persistence.load, { desc = 'Restore session for this directory' })
          vim.keymap.set('n', '<leader>qS', persistence.select, { desc = 'Pick a session to restore' })
          vim.keymap.set('n', '<leader>qd', persistence.stop, { desc = 'Do not save a session on exit' })
        '';
      }

      # Optional render-markdown grammars: html conceals comments, yaml
      # renders frontmatter. markdown and markdown_inline are bundled with
      # Neovim core, whose ftplugin/markdown.lua also starts Treesitter.
      nvim-treesitter-parsers.html
      nvim-treesitter-parsers.yaml

      {
        plugin = render-markdown-nvim;
        type = "lua";
        config = ''
          -- 'i' is added to the default modes so the buffer stays rendered
          -- while typing. Only the cursor line shows raw markdown.
          require('render-markdown').setup({
            render_modes = { 'n', 'c', 't', 'i' },
          })
        '';
      }

      {
        plugin = snacks-nvim;
        type = "lua";
        config = ''
          -- Only image is enabled, every other snacks module stays off.
          -- math is off because it needs tectonic or pdflatex, neither of
          -- which is installed here.
          require('snacks').setup({
            image = {
              enabled = true,
              math = { enabled = false },
            },
          })
        '';
      }
    ];
  };
}
;
}
