# What Blood allows for the rest of the framework

More experiments by an agent on 2026-12-23 with Blood 0.0.19 on macOS, following [the first set](2026-12-23-blood-api-probes.md). They were run while writing the docs for views, forms, the admin and everything else.

## How the docs were checked

As before, stub packages declare every type and function the docs use, and a script copies each Blood example out of the README and docs. Now it covers all 87 examples on 18 pages. Each page is its own package, and models or views a page uses without defining are filled in. All pass `blood check`.

Ten of the examples are tests or snippets that run. Seven of them fail, because the stubs don't render templates, keep rows or send mail. So the examples are legal Blood that fits together, and nothing shows yet that the real thing works.

Removing the database from `main`, and the mailer from a test, were both refused. So were a misspelled field and a value of the wrong type in a filter.

## Results

| Tried | Result |
|---|---|
| A services layer provided inside each mount, `provide { Request.Of(..), BlogViews } { Blog.handle(mut r) }` | Works: two requests see two users |
| The same service swapped by middleware, with the views provided in `main` | No effect on the views |
| A layer changing its own parameters or captured values | Refused |
| A session a view can change: make a `std.sync.Mutex` in one function, pass it to a second that provides the layer, then take the value back | Works |
| A layer making that `Mutex` itself, when it isn't provided in `main` or a test | Refused: "unsupported construct: layer_step" |
| Two middleware layers written as bare names, in either order | Run in the same order both times |
| The same with parentheses, even empty ones | Keep the listed order. The last is outermost |
| `..` in a layer | Passes on the service's other functions |
| `service S default L`, when only a layer needs `S` | Not filled in, even in `main` |
| The same, when `main`'s own `needs` includes `S`, directly or through a bundle | Filled in |
| `needs { djugular.Web }`, a bundle, satisfied by other layers for the same services | Works |
| `.filter { p => p.title.eq("x") }` | Works. `QuerySet` needs a second type parameter, for the struct of fields, because traits have no associated types |
| The same in an `if` condition | Refused: a syntax error |
| `.select_related { p => p.author }` with a field handle that holds its name | Refused: it can't be moved out of `p` |
| The same with a handle that's `Copy`, holding the field's position | Works |
| `@hemorm.Model(ordering: ..)` above a struct | Works |
| A trait djugular owns, implemented for `hemorm.Error` | Works |
| A deriver that runs `http.derive_api` and replaces its call to `http.internal.error_response` | Works. It's below. A hemorm error, a 404 and a redirect from `http.Answered` got the right statuses, and links and the test client still worked |
| A view that lists an error without `djugular.Failure` | Refused |

From reading the source at v0.0.19, not from running it: a path argument that doesn't parse is a 404; `http.Form.get_cloned` takes the first of a repeated value, where Django takes the last; `pkg/http` has no multipart support. `std.crypto.argon2id` is public and runs, and its source says it isn't audited or meant for production.

## The views deriver

`error_answer` is djugular's own function, which asks `djugular.Failure` for the response.

```blood
namespace djugular

/// What djugular asks of an error a view lists: its status. djugular owns it, so it can cover other packages' errors.
pub trait Failure { fn status(e: Self) -> u16 }
impl Failure for Error { fn status(e: Self) -> u16 { match e { .NotFound => 404, _ => 500 } } }
impl Failure for hemorm.Error { fn status(e: Self) -> u16 { match e { .DoesNotExist => 599, _ => 500 } } }
impl Failure for templatelet.Error { fn status(_e: Self) -> u16 { 500 } }
pub fn error_answer<E: Failure>(e: E) -> http.Response { http.Response.status(E.status(e)) }

/// Blood's `http.Api`, except that errors are answered through [[Failure]].
@deriver(derive_views, outputs: [
        "struct {T}.Routes",
        "enum {T}.Route",
        "struct {T}.Url",
        "fn {T}.Routes.register",
        "impl http.ApiTable for {T}.Routes",
        "fn {T}.Url.of",
        "fn {T}.contract",
        "fn {T}.handle",
        "layer {T}.App",
        "struct {T}.Client",
        "fn {T}.Url.{op}",
        "fn {T}.Client.{op}",
    ],
    uses: [http.api, http.get, http.post, http.put, http.patch, http.delete, http.head, http.options, http.query, http.connect, http.trace, http.mount, http.query_params, http.query_struct, http.last_wins, http.headers, http.cookies, http.body, http.form, http.raw_body, http.request, http.ApiTable, http.ApiContract, http.EndpointContract, http.ParamContract, http.ParamIn, http.internal.ParamMode, http.internal.PathMode, http.App, http.At, http.Response, http.Answered, http.RouterBuilder, http.RouteKind, http.ParamEncoding, http.BodyPlan, http.Method, std.Vec, http.internal.query_write_req, http.internal.query_write_opt, http.internal.query_write_vec, http.internal.u32_sat_add, http.internal.u8_sat_add, http.internal.current_param_count, http.internal.require_zero_params, http.internal.register_leaf, http.internal.register_mount, http.internal.layout_mount, http.internal.new_params, http.internal.new_errors, http.internal.push_endpoint, http.internal.push_param, http.internal.push_error, http.internal.mount_endpoints, http.internal.make_contract, http.internal.make_endpoint, http.internal.make_param, http.internal.opt_u64, http.internal.url_new, http.internal.url_lit, http.internal.url_param, http.internal.url_wildcard, http.internal.url_query_struct, http.internal.url_append_query, http.internal.url_join, http.internal.url_join_mount, http.internal.unmatched, http.internal.match_offset, http.internal.in_range, http.internal.take_at, http.internal.unpack_at, http.internal.into_request, http.internal.swap_table, http.internal.req_head, http.internal.req_body_bytes, http.internal.path_param, http.internal.query_pairs, http.internal.query_req, http.internal.query_opt, http.internal.query_vec, http.internal.query_struct, http.internal.header_req, http.internal.header_opt, http.internal.cookie_req, http.internal.cookie_opt, http.internal.body_json, http.internal.body_form, http.internal.body_raw_vec, http.internal.response_empty, http.internal.response_text, http.internal.response_bytes, http.internal.response_json, http.internal.with_empty, http.internal.with_text, http.internal.with_bytes, http.internal.with_json, http.internal.error_response, http.Call, http.ClientRequest, http.ClientResponse, http.internal.client_mount_base, http.internal.client_request, http.internal.client_header_req, http.internal.client_header_opt, http.internal.client_cookie_req, http.internal.client_cookie_opt, http.internal.client_body_json, http.internal.client_body_form, http.internal.client_body_slice, http.internal.client_body_vec, http.internal.client_send, http.internal.client_recv_empty, http.internal.client_recv_text, http.internal.client_recv_bytes, http.internal.client_recv_json, http.internal.client_recv_with_empty, http.internal.client_recv_with_text, http.internal.client_recv_with_bytes, http.internal.client_recv_with_json, error_answer])
pub trait Views {}

@budget(max_steps: 12000000)
pub fn derive_views(s: std.meta.Schema) -> std.meta.DerivePlan {
    let theirs = try { std.meta.declared_use(s, "http.internal.error_response")? } catch { std.meta.Refused { field, reason } => return .Refuse { field, reason } }
    let ours = try { std.meta.declared_use(s, "djugular.error_answer")? } catch { std.meta.Refused { field, reason } => return .Refuse { field, reason } }
    match http.derive_api(s) {
        .Items { types, pats, exprs, items } => {
            let out: Vec<std.meta.ExprNode> = []
            for e in exprs {
                match e {
                    .Call { callee, has_member, member, type_args, args } => {
                        out.push(.Call { callee: if callee.id == theirs.id { ours } else { callee }, has_member, member: member.clone(), type_args: type_args.clone(), args: args.clone() })
                    }
                    _ => out.push(e.clone())
                }
            }
            .Items { types, pats, exprs: out, items }
        }
        other => other
    }
}
```
