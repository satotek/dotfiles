{ pkgs, ... }:
{
  home.packages = with pkgs; [
    bun
    nodejs_26
    oxfmt
    pnpm
    tailwindcss-language-server
    typescript
    vscode-langservers-extracted
  ];
}
