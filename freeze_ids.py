import re
import uuid
from pathlib import Path

MAIN_DIR = Path('main')

# Blocks that must never receive a paragraph id. Each is matched against the
# START of the block, and each requires whatever makes it that kind of block -
# a list marker without its space is just an asterisk in a sentence.
IGNORE_PATTERNS = (
    r'#{1,6}\s',                 # heading
    r'(\*{3,}|-{3,}|_{3,})\s*$',  # horizontal rule
    r'[-*+]\s',                  # unordered list item
    r'\d+[.)]\s',                # ordered list item
    r'\[\^[^\]]+\]:',            # footnote definition
    r'<',                        # raw HTML block or comment
    r'\|',                       # table row
    r'(```|~~~)',                # fenced code
    r'\{:?\s*[.#]',              # a lone attribute list
)

ID_PATTERN = re.compile(r'#p-([a-f0-9]{8})')
ATTR_LAST_LINE = re.compile(r'^(\s*)\{:?\s*([^}]*)\}\s*$')


def get_all_existing_ids(root_dir=None):
    """Every permanent id already in use anywhere in the archive."""
    root_dir = root_dir or MAIN_DIR
    existing_ids = set()

    for md_path in root_dir.rglob('*.md'):
        try:
            existing_ids.update(ID_PATTERN.findall(md_path.read_text(encoding='utf-8')))
        except Exception:
            pass

    return existing_ids


def generate_unique_id(existing_ids):
    while True:
        new_id = uuid.uuid4().hex[:8]
        if new_id not in existing_ids:
            existing_ids.add(new_id)
            return new_id


def should_ignore(block):
    stripped = block.strip()
    if not stripped:
        return True
    return any(re.match(pattern, stripped) for pattern in IGNORE_PATTERNS)


def split_frontmatter(content):
    """Returns (frontmatter, body). The frontmatter text is kept verbatim."""
    if not content.startswith('---'):
        return '', content

    parts = content.split('---', 2)
    if len(parts) < 3:
        return None, None      # unterminated block: leave the file alone

    return '---' + parts[1] + '---', parts[2]


def process_markdown_file(filepath, existing_ids):
    try:
        content = filepath.read_text(encoding='utf-8')
        frontmatter, body = split_frontmatter(content)
        if frontmatter is None:
            return False

        blocks = re.split(r'(\n{2,})', body)
        new_blocks = []
        modified = False
        inside_fence = False

        for block in blocks:
            # Separator chunks come back untouched.
            if not block.strip() or block.startswith('\n'):
                new_blocks.append(block)
                continue

            # Never touch anything inside a fenced code block.
            fences = len(re.findall(r'^\s{0,3}(?:```|~~~)', block, re.MULTILINE))
            was_inside = inside_fence
            if fences % 2 == 1:
                inside_fence = not inside_fence
            if was_inside or inside_fence:
                new_blocks.append(block)
                continue

            block_lines = block.splitlines()

            if should_ignore(block):
                new_blocks.append(block)
                continue
            if any(re.match(r'^\s{0,3}///\s*$', l) for l in block_lines):
                new_blocks.append(block)
                continue
            if any(re.match(r'^\s{0,3}:\s', l) for l in block_lines):
                new_blocks.append(block)
                continue

            # Already carries an id somewhere: leave it exactly as it is.
            if '#p-' in block:
                new_blocks.append(block)
                continue

            lines = block.rstrip().split('\n')
            attr_match = ATTR_LAST_LINE.match(lines[-1])

            if attr_match:
                # The block already ends with an attribute list on its own
                # line; fold the new id into it.
                new_id = generate_unique_id(existing_ids)
                indent, attrs = attr_match.group(1), attr_match.group(2).strip()
                lines[-1] = f"{indent}{{: {attrs} #p-{new_id} }}".replace('{:  ', '{: ')
                block = '\n'.join(lines)
            else:
                # No attribute list yet: add one on a line of its own.
                # NOT on the same line - Python-Markdown will not read it there.
                new_id = generate_unique_id(existing_ids)
                block = '\n'.join(lines) + f"\n{{: #p-{new_id} }}"

            modified = True
            new_blocks.append(block)

        if modified:
            filepath.write_text(frontmatter + ''.join(new_blocks), encoding='utf-8')
            return True

        return False

    except Exception as e:
        print(f"Error processing {filepath}: {e}")
        return False


def assign_permanent_ids(root_dir=None):
    """Entry point used by build.py."""
    root_dir = root_dir or MAIN_DIR
    existing_ids = get_all_existing_ids(root_dir)

    updated_files = 0
    for md_path in root_dir.rglob('*.md'):
        if process_markdown_file(md_path, existing_ids):
            updated_files += 1

    return updated_files


def main():
    print("Scanning project for existing IDs...")
    existing_ids = get_all_existing_ids()
    print(f"Found {len(existing_ids)} existing permanent IDs.")

    print("Assigning IDs to new paragraphs...")
    updated_files = 0

    for md_path in MAIN_DIR.rglob('*.md'):
        if process_markdown_file(md_path, existing_ids):
            print(f"Updated: {md_path}")
            updated_files += 1

    print(f"Done! {updated_files} files were updated.")


if __name__ == '__main__':
    main()
