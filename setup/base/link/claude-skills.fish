# Claude Code only reads ~/.claude/skills, so mirror .agents/skills into .claude/skills.
# Runs before every link (main.fish), which then layers them over whatever is already in ~/.claude/skills.
set claude $DOTFILES/home/base/.claude/skills

for source in $DOTFILES/home/base/.agents/skills/*/SKILL.md
    set name (path basename (path dirname $source))
    # Runs on every link, so only start processes for a mirror that is missing.
    test -L $claude/$name/SKILL.md; and continue
    command mkdir -p $claude/$name
    command ln -sf ../../../.agents/skills/$name/SKILL.md $claude/$name/SKILL.md
end

# Drop mirrors whose skill was removed.
for link in $claude/*/SKILL.md
    test -e $link; and continue
    command rm $link
    command rmdir (path dirname $link) 2>/dev/null
end
