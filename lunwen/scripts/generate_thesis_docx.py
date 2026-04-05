from __future__ import annotations

import os
import re
from pathlib import Path

from docx import Document
from docx.enum.section import WD_SECTION_START
from docx.enum.text import WD_ALIGN_PARAGRAPH
from docx.oxml import OxmlElement
from docx.oxml.ns import qn
from docx.shared import Cm, Pt


BASE_DIR = Path(__file__).resolve().parents[2]
SOURCE_MD = Path(os.environ.get("THESIS_SOURCE_MD", str(BASE_DIR / "lunwen" / "毕业论文.md")))
OUTPUT_DOCX = Path(os.environ.get("THESIS_OUTPUT_DOCX", str(BASE_DIR / "lunwen" / "毕业论文_按模板排版.docx")))


ORIGINALITY_TEXT = (
    "本人所提交的毕业设计《面向事项级身份隔离的分层治理平台设计与实现》，"
    "是在导师的指导下，独立进行研究工作所取得的成果。除文中已经注明引用的内容外，"
    "本设计不包含任何其他个人或集体已经发表或撰写过的研究成果。对本文的研究做出重要贡献的个人和集体，"
    "均已在文中作了明确说明。本人完全意识到本声明的法律后果由本人承担。"
)

AUTHORIZATION_TEXT = (
    "本人完全了解学校关于毕业设计保存、使用和公开的有关规定，同意学校保留并向有关部门或机构送交本设计的复制件和电子文档，"
    "允许毕业设计被查阅和借阅，并可以采用影印、缩印、数字化或其他复制手段保存和汇编本设计。"
)

FIGURE_PLACEHOLDERS = {
    "3.2 总体架构设计": "图 3-1 系统总体架构图（建议后续插入导出的 PNG 或 SVG 图片）",
    "3.4 核心流程设计": "图 3-2 事项治理流程图、图 3-3 代表递进流程图（建议后续插入导出的 PNG 或 SVG 图片）",
    "4.1 合约模块划分": "图 4-1 合约关系图（建议后续插入导出的 PNG 或 SVG 图片）",
    "5.1 前端架构设计": "图 5-1 前端模块图（建议后续插入导出的 PNG 或 SVG 图片）",
}


def set_run_font(run, east_asia: str, west: str, size_pt: float, bold: bool = False, italic: bool = False):
    run.font.name = west
    run._element.rPr.rFonts.set(qn("w:eastAsia"), east_asia)
    run.font.size = Pt(size_pt)
    run.font.bold = bold
    run.font.italic = italic


def add_page_number(paragraph):
    paragraph.alignment = WD_ALIGN_PARAGRAPH.CENTER
    run = paragraph.add_run()
    fld_begin = OxmlElement("w:fldChar")
    fld_begin.set(qn("w:fldCharType"), "begin")
    instr = OxmlElement("w:instrText")
    instr.set(qn("xml:space"), "preserve")
    instr.text = " PAGE "
    fld_sep = OxmlElement("w:fldChar")
    fld_sep.set(qn("w:fldCharType"), "separate")
    fld_end = OxmlElement("w:fldChar")
    fld_end.set(qn("w:fldCharType"), "end")
    run._r.append(fld_begin)
    run._r.append(instr)
    run._r.append(fld_sep)
    run._r.append(fld_end)
    set_run_font(run, "宋体", "Times New Roman", 10.5)


def add_toc(paragraph):
    paragraph.alignment = WD_ALIGN_PARAGRAPH.LEFT
    run = paragraph.add_run()
    begin = OxmlElement("w:fldChar")
    begin.set(qn("w:fldCharType"), "begin")
    instr = OxmlElement("w:instrText")
    instr.set(qn("xml:space"), "preserve")
    instr.text = ' TOC \\o "1-3" \\h \\z \\u '
    separate = OxmlElement("w:fldChar")
    separate.set(qn("w:fldCharType"), "separate")
    hint = OxmlElement("w:t")
    hint.text = "目录将在 Word 中更新后显示（右键目录或按 F9 更新域）"
    end = OxmlElement("w:fldChar")
    end.set(qn("w:fldCharType"), "end")
    run._r.append(begin)
    run._r.append(instr)
    run._r.append(separate)
    run._r.append(hint)
    run._r.append(end)
    set_run_font(run, "宋体", "Times New Roman", 12)


def configure_section(section):
    section.top_margin = Cm(2.5)
    section.bottom_margin = Cm(2.0)
    section.left_margin = Cm(2.0)
    section.right_margin = Cm(2.0)
    try:
        section.gutter = Cm(0.5)
    except Exception:
        pass
    section.header_distance = Cm(1.5)
    section.footer_distance = Cm(1.75)


def clean_text(text: str) -> str:
    text = re.sub(r"`([^`]+)`", r"\1", text)
    text = re.sub(r"\*\*(.*?)\*\*", r"\1", text)
    text = re.sub(r"，见\s*figures/[^。；\n]+", "", text)
    text = text.replace("□□", "")
    return text.strip()


def parse_markdown():
    lines = SOURCE_MD.read_text(encoding="utf-8").splitlines()
    items = []
    buf: list[str] = []

    def flush():
        nonlocal buf
        if buf:
            items.append(("paragraph", clean_text(" ".join(buf))))
            buf = []

    for line in lines:
        heading = re.match(r"^(#{1,6})\s+(.+)$", line)
        if heading:
            flush()
            items.append(("heading", len(heading.group(1)), clean_text(heading.group(2))))
            continue
        if not line.strip():
            flush()
            continue
        if line.lstrip().startswith("- "):
            flush()
            items.append(("bullet", clean_text(line.strip()[2:])))
            continue
        buf.append(line.strip())
    flush()
    return items


def build_content(items):
    title = None
    abstract: list[str] = []
    english_abstract: list[str] = []
    body: list[tuple[str, int | str, str]] = []
    references: list[str] = []

    state = None
    for item in items:
        kind = item[0]
        if kind == "heading":
            _, level, text = item
            if level == 1:
                title = text
                continue
            if level == 2:
                if text.startswith("封面信息") or text.startswith("目录（"):
                    state = "skip"
                    continue
                if text == "摘要":
                    state = "abstract"
                    continue
                if text == "英文摘要":
                    state = "english_abstract"
                    continue
                if text == "致谢":
                    state = "body"
                    body.append(("heading", 1, text))
                    continue
                if text == "参考文献":
                    state = "references"
                    continue
                if re.match(r"^第[一二三四五六七八九十0-9]+章", text):
                    state = "body"
                    body.append(("heading", 1, text))
                    continue
            if state == "body":
                heading_text = text
                m = re.match(r"^(\d+(?:\.\d+)*)", heading_text)
                depth = 2
                if m:
                    depth = m.group(1).count(".") + 1
                body.append(("heading", depth, heading_text))
        elif kind == "paragraph":
            text = item[1]
            if not text:
                continue
            if state == "abstract":
                abstract.append(text)
            elif state == "english_abstract":
                english_abstract.append(text)
            elif state == "body":
                body.append(("paragraph", 0, text))
            elif state == "references":
                references.append(text)
        elif kind == "bullet":
            text = item[1]
            if state == "references":
                references.append(text)

    return {
        "title": title or "毕业论文",
        "abstract": abstract,
        "english_abstract": english_abstract,
        "body": body,
        "references": references,
    }


def add_paragraph(doc: Document, text: str, kind: str = "body"):
    p = doc.add_paragraph()
    run = p.add_run(text)

    if kind == "cover_school":
        p.alignment = WD_ALIGN_PARAGRAPH.CENTER
        p.paragraph_format.space_before = Pt(0)
        p.paragraph_format.space_after = Pt(0)
        set_run_font(run, "黑体", "Times New Roman", 18, bold=True)
    elif kind == "cover_type":
        p.alignment = WD_ALIGN_PARAGRAPH.CENTER
        p.paragraph_format.space_before = Pt(12)
        p.paragraph_format.space_after = Pt(12)
        set_run_font(run, "黑体", "Times New Roman", 22, bold=True)
    elif kind == "cover_title":
        p.alignment = WD_ALIGN_PARAGRAPH.CENTER
        p.paragraph_format.space_before = Pt(36)
        p.paragraph_format.space_after = Pt(36)
        p.paragraph_format.line_spacing = Pt(24)
        set_run_font(run, "黑体", "Times New Roman", 22, bold=True)
    elif kind == "cover_info":
        p.alignment = WD_ALIGN_PARAGRAPH.LEFT
        p.paragraph_format.left_indent = Cm(5.0)
        p.paragraph_format.space_before = Pt(6)
        p.paragraph_format.space_after = Pt(6)
        set_run_font(run, "仿宋", "Times New Roman", 16)
    elif kind == "heading1":
        p.alignment = WD_ALIGN_PARAGRAPH.CENTER
        p.paragraph_format.space_before = Pt(40)
        p.paragraph_format.space_after = Pt(20)
        p.paragraph_format.line_spacing = Pt(20)
        set_run_font(run, "黑体", "Times New Roman", 15, bold=True)
    elif kind == "heading2":
        p.alignment = WD_ALIGN_PARAGRAPH.LEFT
        p.paragraph_format.space_before = Pt(24)
        p.paragraph_format.space_after = Pt(6)
        p.paragraph_format.line_spacing = Pt(20)
        set_run_font(run, "黑体", "Times New Roman", 14, bold=True)
    elif kind == "heading3":
        p.alignment = WD_ALIGN_PARAGRAPH.LEFT
        p.paragraph_format.space_before = Pt(12)
        p.paragraph_format.space_after = Pt(6)
        p.paragraph_format.line_spacing = Pt(20)
        set_run_font(run, "黑体", "Times New Roman", 12, bold=True)
    elif kind == "abstract_title":
        p.alignment = WD_ALIGN_PARAGRAPH.CENTER
        p.paragraph_format.space_before = Pt(40)
        p.paragraph_format.space_after = Pt(20)
        p.paragraph_format.line_spacing = Pt(20)
        set_run_font(run, "黑体", "Times New Roman", 15, bold=True)
    elif kind == "abstract_en_title":
        p.alignment = WD_ALIGN_PARAGRAPH.CENTER
        p.paragraph_format.space_before = Pt(40)
        p.paragraph_format.space_after = Pt(20)
        p.paragraph_format.line_spacing = Pt(20)
        set_run_font(run, "Arial", "Arial", 15, bold=True)
    elif kind == "abstract_body_cn":
        p.alignment = WD_ALIGN_PARAGRAPH.JUSTIFY
        p.paragraph_format.space_before = Pt(0)
        p.paragraph_format.space_after = Pt(0)
        p.paragraph_format.line_spacing = Pt(20)
        set_run_font(run, "宋体", "Times New Roman", 12)
    elif kind == "abstract_body_en":
        p.alignment = WD_ALIGN_PARAGRAPH.JUSTIFY
        p.paragraph_format.space_before = Pt(0)
        p.paragraph_format.space_after = Pt(0)
        p.paragraph_format.line_spacing = Pt(20)
        set_run_font(run, "Times New Roman", "Times New Roman", 12)
    elif kind == "body":
        p.alignment = WD_ALIGN_PARAGRAPH.JUSTIFY
        p.paragraph_format.first_line_indent = Pt(24)
        p.paragraph_format.space_before = Pt(0)
        p.paragraph_format.space_after = Pt(0)
        p.paragraph_format.line_spacing = Pt(20)
        set_run_font(run, "宋体", "Times New Roman", 12)
    elif kind == "body_no_indent":
        p.alignment = WD_ALIGN_PARAGRAPH.JUSTIFY
        p.paragraph_format.space_before = Pt(0)
        p.paragraph_format.space_after = Pt(0)
        p.paragraph_format.line_spacing = Pt(20)
        set_run_font(run, "宋体", "Times New Roman", 12)
    elif kind == "placeholder":
        p.alignment = WD_ALIGN_PARAGRAPH.CENTER
        p.paragraph_format.space_before = Pt(6)
        p.paragraph_format.space_after = Pt(6)
        p.paragraph_format.line_spacing = Pt(20)
        set_run_font(run, "宋体", "Times New Roman", 10.5, italic=True)
    elif kind == "reference":
        p.alignment = WD_ALIGN_PARAGRAPH.JUSTIFY
        p.paragraph_format.space_before = Pt(0)
        p.paragraph_format.space_after = Pt(0)
        p.paragraph_format.line_spacing = Pt(20)
        set_run_font(run, "宋体", "Times New Roman", 12)
    else:
        set_run_font(run, "宋体", "Times New Roman", 12)
    return p


def add_cover(doc: Document, title: str):
    add_paragraph(doc, "河北工程技术学院", "cover_school")
    add_paragraph(doc, "本科生毕业设计", "cover_type")
    add_paragraph(doc, title, "cover_title")
    add_paragraph(doc, "姓    名：__________________", "cover_info")
    add_paragraph(doc, "学    号：__________________", "cover_info")
    add_paragraph(doc, "院    系：__________________", "cover_info")
    add_paragraph(doc, "专    业：__________________", "cover_info")
    add_paragraph(doc, "指导教师：__________________", "cover_info")
    add_paragraph(doc, "完成时间：______年______月______日", "cover_info")


def add_declaration_pages(doc: Document):
    doc.add_page_break()
    add_paragraph(doc, "毕业设计原创性声明", "heading1")
    add_paragraph(doc, ORIGINALITY_TEXT, "body_no_indent")
    add_paragraph(doc, "设计作者（签名）：__________________", "body_no_indent")
    add_paragraph(doc, "指导教师确认（签名）：__________________", "body_no_indent")
    add_paragraph(doc, "日      期：______年______月______日", "body_no_indent")

    doc.add_page_break()
    add_paragraph(doc, "毕业设计版权使用授权书", "heading1")
    add_paragraph(doc, AUTHORIZATION_TEXT, "body_no_indent")
    add_paragraph(doc, "设计作者（签名）：__________________", "body_no_indent")
    add_paragraph(doc, "指导教师（签名）：__________________", "body_no_indent")
    add_paragraph(doc, "日      期：______年______月______日", "body_no_indent")


def add_front_matter(doc: Document, content: dict):
    doc.add_page_break()
    add_paragraph(doc, "摘  要", "abstract_title")
    for paragraph in content["abstract"]:
        if paragraph.startswith("关键词："):
            add_paragraph(doc, paragraph, "abstract_body_cn")
        else:
            add_paragraph(doc, paragraph, "abstract_body_cn")

    doc.add_page_break()
    add_paragraph(doc, "ABSTRACT", "abstract_en_title")
    for paragraph in content["english_abstract"]:
        add_paragraph(doc, paragraph, "abstract_body_en")

    doc.add_page_break()
    add_paragraph(doc, "目  录", "heading1")
    p = doc.add_paragraph()
    add_toc(p)


def add_body(doc: Document, content: dict):
    doc.add_section(WD_SECTION_START.NEW_PAGE)
    for section in doc.sections:
        configure_section(section)
        footer_p = section.footer.paragraphs[0] if section.footer.paragraphs else section.footer.add_paragraph()
        footer_p.clear()
        add_page_number(footer_p)

    first_chapter = True
    for kind, depth, text in content["body"]:
        if kind == "heading":
            if depth == 1:
                if not first_chapter:
                    doc.add_page_break()
                first_chapter = False
                add_paragraph(doc, text, "heading1")
            elif depth == 2:
                add_paragraph(doc, text, "heading2")
                if text in FIGURE_PLACEHOLDERS:
                    add_paragraph(doc, FIGURE_PLACEHOLDERS[text], "placeholder")
            else:
                add_paragraph(doc, text, "heading3")
        elif kind == "paragraph":
            add_paragraph(doc, text, "body")


def add_references(doc: Document, content: dict):
    if content["references"]:
        doc.add_page_break()
        add_paragraph(doc, "参考文献", "heading1")
        for ref in content["references"]:
            add_paragraph(doc, ref, "reference")


def generate():
    items = parse_markdown()
    content = build_content(items)
    doc = Document()
    configure_section(doc.sections[0])
    footer_p = doc.sections[0].footer.paragraphs[0]
    footer_p.clear()
    add_page_number(footer_p)

    add_cover(doc, content["title"])
    add_declaration_pages(doc)
    add_front_matter(doc, content)
    add_body(doc, content)
    add_references(doc, content)

    OUTPUT_DOCX.parent.mkdir(parents=True, exist_ok=True)
    doc.save(OUTPUT_DOCX)
    print(f"generated: {OUTPUT_DOCX}")


if __name__ == "__main__":
    generate()
