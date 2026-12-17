-- 'helplang'=jaで引く日本語ヘルプ本体。
-- lazy.nvimは未読み込みのプラグインのdoc/を索引しないため、:hやヘルプのpickerから
-- 常に引けるよう起動時に読み込む。Luaを含まずruntimepathに加わるだけなので軽い。

-- 同梱のdoc/tags-jaはVimが生成したもので先頭に!_TAG_FILE_ENCODING行を持つ。
-- Neovimの:helptagsはその行を書かずに上書きするため差分になるが、lazy.nvimが
-- 例外扱いするのはdoc/tagsだけで、git.statusの検査で「local changes」と判定され
-- 更新が止まる。lazy.nvimの:helptagsが走った直後と、中断して戻し損ねた次の起動で
-- 元に戻す。
local function restore_tags_ja(dir)
  local tags = vim.fs.joinpath(dir, "doc", "tags-ja")
  local file = io.open(tags, "r")
  if not file then
    return
  end
  local header = file:read("*l")
  file:close()
  if header and header:match("^!_TAG_FILE_ENCODING") then
    return
  end
  vim.system({ "git", "-C", dir, "checkout", "--", "doc/tags-ja" }):wait()
end

return {
  {
    "vim-jp/vimdoc-ja",
    lazy = false,
    init = function(plugin)
      restore_tags_ja(plugin.dir)
    end,
    build = function(plugin)
      restore_tags_ja(plugin.dir)
    end,
  },
}
