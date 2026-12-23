#!/usr/bin/env python3
"""Check that every Blood example in the README and docs compiles against the stubs.

Each page becomes a package in build/, next to a copy of the stubs. Snippets are
wrapped in a function or a test, and anything a page uses without defining comes
from FILL_IN. Then `blood check` runs on the lot.
"""
import os, pathlib, re, shutil, subprocess, sys

stubs = pathlib.Path(__file__).resolve().parent
repo, out = stubs.parent, stubs / "build"
STUBS = ["templatelet", "hemorm", "forms", "bloodline", "djugular"]
ALL = "caps: [.Clock, .Fs, .Net, .Process, .Random, .Scheduler, .Env, .Stdio]"
SOME = "caps: [.Clock, .Fs, .Net, .Process, .Random, .Scheduler]"
DEPS = f'deps: [Dep {{ name: "djugular", {ALL} }}, Dep {{ name: "templatelet" }}, Dep {{ name: "hemorm", {SOME} }}, Dep {{ name: "forms", {SOME} }}, Dep {{ name: "bloodline" }}, Dep {{ name: "http", source: .Blood, {SOME} }}]'
TOP = re.compile(r"^(namespace|@derive|pub |struct |fn |layer |service |test |impl |///)")
NEEDS = "needs { djugular.Web } fails { hemorm.Error, templatelet.Error, djugular.Error }"
ERR = "fails { djugular.Error, hemorm.Error }"
MOUNT = 'provide { djugular.Request.Of(djugular.incoming(r)), %s } { djugular.finish(%s.handle(mut r)) }'
# name: (how to tell a page uses it, what it is if the page doesn't define it)
FILL_IN = {
"User": (r"(?<!\.)\bUser\b", '@derive(hemorm.Model)\n@hemorm.Model(display: "username")\npub struct User { id: i64 = 0, username: str, email: str, is_active: bool = true }'),
"Status": (r"\bStatus\b|\.Draft|\.Published", "@derive(Eq, Show, hemorm.Choices)\npub enum Status { Draft, Published }"),
"Tag": (r"\bTag\b|\.tags\b", "@derive(hemorm.Model)\npub struct Tag { id: i64 = 0, name: str }"),
"Post": (r"\bPost\b", '''@derive(hemorm.Model)
@hemorm.Model(display: "title")
pub struct Post {
    id: i64 = 0
    title: str
    slug: str = ""
    body: str = ""
    status: Status = .Draft
    votes: i64 = 0
    published_at: Option<std.time.Timestamp> = .None
    tags: hemorm.ManyToMany<Tag> = hemorm.many()
    @hemorm.Model(on_delete: .Cascade) author: hemorm.ForeignKey<djugular.auth.User>
}'''),
"Comment": (r"\bComment\b", "@derive(hemorm.Model)\npub struct Comment { id: i64 = 0, name: str, body: str, @hemorm.Model(on_delete: .Cascade) post: hemorm.ForeignKey<Post> }"),
"DetailPage": (r"\bDetailPage\b", "@derive(templatelet.Context)\nstruct DetailPage { post: Post }"),
"PostForm": (r"\bPostForm\b", "@derive(forms.Form)\npub struct PostForm { title: str, body: str }"),
"PostPage": (r"\bPostPage\b", "@derive(templatelet.Context)\nstruct PostPage { form: forms.Bound<PostForm> }"),
"SignUpForm": (r"\bSignUpForm\b", "@derive(forms.Form)\npub struct SignUpForm { email: str, password: str, again: str }"),
"SignUpPage": (r"\bSignUpPage\b", "@derive(templatelet.Context)\nstruct SignUpPage { form: forms.Bound<SignUpForm> }"),
"MoveForm": (r"\bMoveForm\b", "@derive(forms.Form)\npub struct MoveForm { author: hemorm.ForeignKey<User> }"),
"LoginForm": (r"\bLoginForm\b", "@derive(forms.Form)\npub struct LoginForm { username: str, password: str }"),
"Blog": (r"\bBlog\.", f'''@derive(djugular.Views)
pub service Blog {{
    @http.get(path: "/posts/{{id}}/")
    fn detail(id: i64) -> http.Response {ERR}
    @http.get(path: "/posts/new/")
    fn new() -> http.Response {ERR}
    @http.post(path: "/posts/new/")
    fn create() -> http.Response {ERR}
}}'''),
"BlogViews": (r"\bBlogViews\b", f'''pub layer BlogViews: Blog needs {{ djugular.Web }} {{
    fn detail(id: i64) -> http.Response {ERR} {{ http.Response.text(200, "post ${{id}}") }}
    fn new() -> http.Response {ERR} {{ let _ = djugular.auth.login_required()?; http.Response.text(200, "new") }}
    fn create() -> http.Response {ERR} {{
        let _ = djugular.auth.login_required()?
        let form = PostForm.bind(djugular.Request.post()).model(Post.model())
        match form.clean() {{ .Some(_) => djugular.redirect("/"), .None => djugular.render("blog/form.html", PostPage {{ form }})? }}
    }}
}}'''),
"Site": (r"\bSite\b", '@derive(http.Api)\npub service Site {\n    @http.mount(path: "/")\n    fn blog(mut r: http.At<Blog.Routes>) -> http.Response\n}'),
"Urls": (r"\bUrls\b", "layer Urls: Site needs { djugular.Project } {\n    fn blog(mut r: http.At<Blog.Routes>) -> http.Response { " + MOUNT % ("BlogViews", "Blog") + " }\n}"),
"app": (r"(?<!\.)\bapp\(\)", 'pub fn app() -> djugular.App { djugular.App { name: "blog", models: [Post.model()] } }'),
"settings": (r"(?<!\.)\bsettings\(\)", 'pub fn settings() -> djugular.Settings { djugular.Settings { apps: [djugular.auth.app(), app()], urls: Site.contract(), secret_key: "test" } }'),
"welcome": (r"\bwelcome\(", 'fn welcome(email: str) needs { djugular.mail.Mailer } fails { djugular.Error } { djugular.mail.send(djugular.mail.Message { to: [email.clone()], subject: "Welcome", body: "Hello" })? }'),
}


def examples(page):
    text = page.read_text()
    found = re.finditer(r"^```blood\n(.*?)^```", text, re.S | re.M)
    return [(text[: m.start()].count("\n") + 2, m[1]) for m in found]


def write_package(name, page):
    """Write one page's examples as a package, and say how many there were."""
    package = out / name
    package.mkdir()
    top, migrations = [], []
    found = examples(page)
    for line, code in found:
        mark = f"// {page.relative_to(repo)}:{line}\n"
        code = code.replace("blog.migrations", f"{name}.migrations")
        code = re.sub(r"^namespace.*\n", "", code).lstrip("\n")
        if "bloodline.Migration {" in code:
            migrations.append(mark + code)
        elif TOP.match(code):
            top.append(mark + code)
        elif re.search(r"^provide", code, re.M):
            top.append(mark + f'test "line {line}" {{\n    provide {{ std.sys.Host }} {{\n{code}}}\n}}\n')
        else:
            top.append(mark + f"fn line_{line}() {NEEDS} {{\n{code}}}\n")

    body = "\n".join(top)
    defined = set(re.findall(r"^(?:pub )?(?:struct|enum|service|layer|fn) (\w+)\b(?!\.)", body, re.M))
    used = {}
    while True:
        text = "\n".join([body, *used.values()])
        more = {k: code for k, (use, code) in FILL_IN.items() if k not in defined | used.keys() and re.search(use, text)}
        if not more:
            break
        used.update(more)

    entry = f'entry: "{name}.main", ' if "fn main()" in body else ""
    (package / "package.blood").write_text(f'Package {{ name: "{name}", {entry}{DEPS} }}\n')
    (package / "main.blood").write_text(f"namespace {name}\n\n{body}\n// filled in\n" + "\n".join(used.values()) + "\n")
    names = ", ".join(f"{n}()" for n in re.findall(r"pub fn (m\d+\w*)", "".join(migrations)))
    (package / "migrations.blood").write_text(
        f"namespace {name}.migrations\n\n" + "\n".join(migrations) + f"\npub fn all() -> Vec<bloodline.Migration> {{ [{names}] }}\n"
    )
    return len(found)


def main():
    blood = shutil.which("blood") or os.path.expanduser("~/.blood/bin/blood")
    if not os.path.exists(blood):
        sys.exit("Blood isn't installed: see https://blood-lang.org")

    out.mkdir(exist_ok=True)
    for old in out.iterdir():
        if old.name != ".blood":  # Blood's cache
            shutil.rmtree(old) if old.is_dir() else old.unlink()
    for name in STUBS:
        shutil.copytree(stubs / name, out / name)

    counts = {}
    for page in [repo / "README.md", *sorted((repo / "docs").glob("*.md"))]:
        if examples(page):
            name = "readme" if page.parent == repo else f"doc_{page.stem}"
            counts[name] = write_package(name, page)

    members = ", ".join(f'"{name}"' for name in [*STUBS, *counts])
    workspace = (stubs / "workspace.blood").read_text()
    (out / "workspace.blood").write_text(re.sub(r"members: \[.*?\]", f"members: [{members}]", workspace, flags=re.S))
    shutil.copy(stubs / "package.lock", out)

    print(f"{sum(counts.values())} examples on {len(counts)} pages", flush=True)
    sys.exit(subprocess.run([blood, "check"], cwd=out).returncode)


main()
