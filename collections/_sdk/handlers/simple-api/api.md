---
title: "SimpleAPI HTTP"
slug: "handlers-simple-api-http"
excerpt: "Framework for defining HTTP APIs with the Canvas SDK."
---

The Canvas SDK provides a way to define an HTTP API with any number of endpoints in your instance.
Developers can define the routes and implement the code that will handle incoming HTTP requests.

This feature allows developers to create endpoints that can receive webhook events from other
services. An endpoint receiving a request can invoke Effects in a Canvas instance, send another
request to a different service, or simply return a response back to the requester.

## Quickstart

Follow the instructions in
[Your First Plugin (with Claude Code)](https://docs.canvasmedical.com/guides/your-first-plugin-with-claude-code/) to create a plugins
project. For this exercise, use `my_api` as your project (i.e. plugin) name.

Open [`CANVAS_MANIFEST.json`](/sdk/canvas_manifest/) in your editor. You can modify filenames, directory structures, and
class names as you see fit in your project, but for this exercise, we are just going to set the
value at `components -> handlers -> 0 -> class` to be `my_api.handlers.my_handler:MyAPI`.

We're going to need a secret value for authentication. The instructions for declaring secrets are
outlined on the [Your First Plugin (Manual)](https://docs.canvasmedical.com/guides/your-first-plugin/) page.
Declare a secret in `CANVAS_MANIFEST.json` named `my-api-key`.

Open `my_api/handlers/my_handler.py` and replace the contents of the file with this code:

```python
from hmac import compare_digest

from canvas_sdk.effects import Effect
from canvas_sdk.effects.simple_api import JSONResponse, Response
from canvas_sdk.handlers.simple_api import APIKeyCredentials, SimpleAPIRoute


class MyAPI(SimpleAPIRoute):
    PATH = "/routes/hello-world"

    def authenticate(self, credentials: APIKeyCredentials) -> bool:
        provided_api_key = credentials.key
        api_key = self.secrets["my-api-key"]

        # compare_digest requires bytes, so we must encode the strings
        return compare_digest(provided_api_key.encode(), api_key.encode())

    def get(self) -> list[Response | Effect]:
        return [
            JSONResponse({"message": "Hello world!"})
        ]
```

The next step is to deploy your plugin; the instructions for doing so are on the
[Your First Plugin (Manual)](https://docs.canvasmedical.com/guides/your-first-plugin/) page.

You can see in the code above that the `authenticate` method is going to authenticate using API key
authentication. We've already declared the secret, so now we need to generate a value and set it on
your instance. You can generate an API key like this:

```shell
python -c "import secrets; print(secrets.token_hex(16))"
```

Copy the value that it prints out and set the value for `my-api-key` in your plugin secrets on your
instance.

Now that your plugin is deployed and your secret is set, you can send requests to your endpoint with
`curl`. The `curl` command would look like the following (note that you will need to supply your
instance name and API key):

```shell
curl --location 'https://<instance-name>.canvasmedical.com/plugin-io/api/my_api/routes/hello-world' \
     --header 'Authorization: <api-key>'
```

## Defining APIs

The Canvas SDK offers two styles for defining API endpoints. To implement an API endpoint or set of
endpoints using one of the two styles, your handler will simply inherit from a specific base class.
The following HTTP verbs are supported:

* GET
* POST
* PUT
* DELETE
* PATCH

### SimpleAPIRoute

For handlers that inherit from **SimpleAPIRoute**, you set a class variable in your handler called
`PATH` as in the example above, and then implementations of the HTTP verbs you wish to support on
that path. The method names will match the names of the HTTP verbs, but lowercased.

The plugin name and the `PATH` value together will form the unique part of the full URL for your
endpoint. The format of the full URL will be:

`https://<instance-name>.canvasmedical.com/plugin-io/api/<plugin-name>/<PATH>`

We can adapt the previous example to add a POST endpoint for the same route on the same handler:

```python
from canvas_sdk.effects import Effect
from canvas_sdk.effects.simple_api import JSONResponse, Response
from canvas_sdk.handlers.simple_api import APIKeyCredentials, SimpleAPIRoute


class MyAPI(SimpleAPIRoute):
    PATH = "/routes/hello-world"

    def authenticate(self, credentials: APIKeyCredentials) -> bool:
        ...

    def get(self) -> list[Response | Effect]:
        return [
            JSONResponse({"message": "Hello world from my GET endpoint!"})
        ]

    def post(self) -> list[Response | Effect]:
        return [
            JSONResponse({"message": "Hello world from my POST endpoint!"})
        ]
```

The handler can now respond to both GET and POST requests at `/routes/hello-world`.

### SimpleAPI

For handlers that inherit from **SimpleAPI**, the syntax is a little different. You can include any
number of endpoints in your handler class, and you can name your route handling methods anything you
wish. Here is an example:

```python
from canvas_sdk.effects import Effect
from canvas_sdk.effects.simple_api import JSONResponse, Response
from canvas_sdk.handlers.simple_api import APIKeyCredentials, SimpleAPI, api


class MyAPI(SimpleAPI):
    PREFIX = "/routes"

    def authenticate(self, credentials: APIKeyCredentials) -> bool:
        ...

    @api.get("/hello-world")
    def hello_world_get(self) -> list[Response | Effect]:
        return [
            JSONResponse({"message": "Hello world from my GET endpoint!"})
        ]

    @api.post("/hello-world")
    def hello_world_post(self) -> list[Response | Effect]:
        return [
            JSONResponse({"message": "Hello world from my POST endpoint!"})
        ]

    @api.get("/goodbye")
    def goodbye_get(self) -> list[Response | Effect]:
        return [
            JSONResponse({"message": "Goodbye from my GET endpoint!"})
        ]
```

This syntax will be familiar if you have used Python API frameworks like `Flask` or `FastAPI`. The
decorator functions are named for the HTTP verb you wish to implement on the route, and the URL path
is passed into the decorator function. If you have many endpoints that you wish to share the same
authentication, this syntax may be more convenient.

You can also specify a path `PREFIX` value for endpoint grouping purposes, as shown in the example
above. If you have multiple endpoints that will all have the same path prefix, you can specify it by
setting a value for `PREFIX`. With `PREFIX` set, each endpoint does not have to individually specify
the `/routes` portion of the URL path.

### Path patterns

If you want to set up an endpoint that will respond to requests where the path matches a pattern
rather than an exact string, you can use a path pattern. This is common in cases where the path of
an endpoint contains a resource identifier.

You can specify a path pattern by by denoting any number of the path parameters in the path using
`<>` syntax, with the name of the path parameters in between the angle brackets. Path parameter
names must be be unique within the path. They can also be specified in the path prefix (for
**SimpleAPI** handlers).

Path parameters will be extracted from the path and will be available on the
[request object](#request-objects) in the `path_params` attribute.

In the example below, the value `id` is specified as part of the path, and can be accessed by the
handler:

```python
from canvas_sdk.effects import Effect
from canvas_sdk.effects.simple_api import JSONResponse, Response
from canvas_sdk.handlers.simple_api import APIKeyCredentials, SimpleAPIRoute


class MyAPI(SimpleAPIRoute):
    PATH = "/routes/hello-world/<id>"

    def authenticate(self, credentials: APIKeyCredentials) -> bool:
        ...

    def get(self) -> list[Response | Effect]:
        id_ = self.request.path_params["id"]

        return [
            JSONResponse(
                {
                    "message": "Hello world from my GET endpoint!",
                    "id": id_
                }
            )
        ]
```

#### Path matching

When you specify routes using path patterns, it is possible that multiple endpoints may match with a
request. This has a few implications that need to be considered, because only one endpoint can
provide a response.

If the endpoints that match are all part of the same handler class, then the request will be handled
by the endpoint that appears highest up in the class definition, i.e. the one that is defined first.
Consider two endpoints specified to match the following patterns:

```generic
/routes/hello-world/current-user
/routes/hello-world/<id>
```

The first uses an exact match, and the second uses a pattern. The path
`/routes/hello-world/current-user` matches both of those patterns. However, if you register the
second endpoint first it would never be possible for a request with the path of
`/routes/hello-world/current-user` to match with the endpoint for
`/routes/hello-world/current-user`. If you need to define endpoints that use exact matching that may
overlap with endpoints defined with path patterns, order must be carefully considered.

If, however, you have defined multiple **SimpleAPIRoute** or **SimpleAPI** handlers, and a request
matches with multiple endpoints across these handlers, an error condition will result. There is not
a way to specify priority across handlers, so if you need fine-grained control over request routing
for endpoints that use path patterns, make sure they are contained within the same handler class.

### Request objects

When a handler is invoked to handle an incoming HTTP request, the request object is available as an
attribute on the handler. The request method, path, query parameters, content type, and body are all
available as attributes on the request object:

```python

from canvas_sdk.effects import Effect
from canvas_sdk.effects.simple_api import JSONResponse, Response
from canvas_sdk.handlers.simple_api import APIKeyCredentials, SimpleAPIRoute

from logger import log


class MyAPI(SimpleAPIRoute):
    PATH = "/routes/hello-world"

    def authenticate(self, credentials: APIKeyCredentials) -> bool:
        ...

    def get(self) -> list[Response | Effect]:
        request = self.request

        # HTTP method
        method = request.method

        # URL path component
        path = request.path

        # Raw query string
        query_string = request.query_string

        # Query parameters as a key-value mapping
        query_params = request.query_params

        # Request headers
        headers = request.headers

        # Request body content type
        content_type = request.content_type

        # Raw body
        body = request.body

        # JSON body as a Python dictionary (for requests with application/json content types)
        json_body = request.json()

        # Body as plain text
        text_body = request.text()

        # Body parsed as form data
        form_data = request.form_data()

        return [
            JSONResponse({"message": "Hello world!"})
        ]
```

#### Key-value mappings

Attributes on the request object like headers, query parameters, and form data can in most cases be
represented by mappings containing key-value pairs (e.g. Python dictionaries) with a small caveat:
keys are not required to be unique. Because of this, there can be more than one value per key.

These attributes are represented by a data structure that most of the time will behave like a Python
dictionary, unless you want to access the additional values for a key. If you do request the value for
a key using standard dictionary syntax, you will get the first value that was encountered for that
key. If you want the other values, you will need to use different methods to access them.

Here is an example showing how to access the additional values:

```python?partial=true
# Request sent to /route?value1=a&value1=b&value2=c
query_params = request.query_params

# Get the first value for value1
value1: str = query_params["value1"]

# Get all values for value1 with get_list
value1_all: list[str] = query_params.get_list("value1")

# Iterate over all query parameters (repeating keys if necessary) with multi_items
for key, value in query_params.multi_items():
    log.info(f"key:   {key}")
    log.info(f"value: {value}")
```

#### Forms

If your endpoint is set up to accept `application/x-www-form-urlencoded` or `multipart/form-data`
data, there is method named `form_data` on the request object that will parse the request body. This
method will return a key-value mapping containing `FormPart` objects, each of which represents a
subpart of the form.

Every subpart in a form has a name, and these names are the keys in the mapping that is returned by
the method. A `FormPart` can represent either a simple string value or a file. A `FormPart` that
represents a string will have attributes for `name` and `value`. A `FormPart` that represents a file
will have attributes for `name`, `filename`, `content`, `content_type`.

If the content type of a request is `application/x-www-form-urlencoded`, then all `FormPart` objects
will represent simple string values. If the content type of a request is `multipart/form-data`, then
each `FormPart` object may represent either a simple string value or a file.

Here is an example of how to use the `form_data` method to iterate over the subparts of a request
body with form data:

```python?partial=true
form_data = request.form_data()

# To iterate over all parts, we have to use the multi_items method because there may be more than
# one part with the same name
for name, part in form_data.multi_items():
    log.info(f"part name:    {name}")

    if part.is_file():
        # It's a file
        log.info(f"content:      {part.content}")
        log.info(f"filename:     {part.filename}")
        log.info(f"content type: {part.content_type}")
    else:
        # It's a simple string
        log.info(f"value:        {part.value}")
```

If you know the name of the subparts you are looking for, you can also access the subparts directly
by looking up the name in the mapping returned by `form_data`:

```python?partial=true
form_data = request.form_data()

# Get the first part named "my-part-name"
part = form_data["my-part-name"]

# Get all parts named "my-part-name"
parts_all = form_data.get_list("my-part-name")
```

#### Storing uploaded files

To save an uploaded file on a Canvas record, declare the route with `file_uploads="stored"`. Examples include an insurance card image on a coverage or an attachment on a message. Canvas then stores each file in a `multipart/form-data` request before your handler runs, and `form_data()` returns a `StoredFilePart` for each file field instead of the file's bytes. Pass the part's `key` to an effect that accepts upload keys:

- [`Coverage`](/sdk/effect-coverage/): `card_image_front_upload_key` and `card_image_back_upload_key`
- [`PatientIdentificationCard`](/sdk/effect-patient-identification-card/): `image_upload_key`
- [`Message`](/sdk/effect-messages/#attaching-files): `attachment_upload_keys`
- [`VisualExamFindingCommand`](/sdk/commands/#visualexamfinding): `image_upload_key`

The file never passes through your plugin or the effect payload.

`file_uploads="stored"` works on POST and PUT routes only. On a `SimpleAPI` class, pass it to the decorator. On a `SimpleAPIRoute`, set the class attribute `FILE_UPLOADS = "stored"`, which applies to its `post` and `put` methods. Setting `FILE_UPLOADS` on a `SimpleAPIRoute` that has no `post` or `put` method raises a `PluginError` when the class is defined. The default is `"passthrough"`, which passes file bytes to your handler.

A route declared with `file_uploads="stored"` takes `multipart/form-data` requests only. Canvas answers a request with any other content type with **400 Bad Request** without calling your handler.

A `StoredFilePart` has these attributes:

| Attribute        | Type            | Description                                                                 |
|------------------|-----------------|-----------------------------------------------------------------------------|
| `name`           | `str`           | The name of the form field.                                                 |
| `filename`       | `str`           | The filename the client sent.                                               |
| `content_type`   | `str` or `None` | The content type the client declared for the file.                          |
| `content_length` | `int`           | The size of the file in bytes.                                              |
| `key`            | `str` or `None` | The key of the stored file. `None` when the upload failed.                  |
| `error`          | `str` or `None` | A code such as `"s3_upload_failed"` when the upload failed; otherwise `None`. |

Canvas stores each file separately, so one failed file doesn't stop the others in the request. When every file in the request fails, Canvas answers with **502 Bad Gateway** without calling your handler. Otherwise, failed uploads come back alongside successful ones, so check `error` before you read `key`:

```python
from http import HTTPStatus

from canvas_sdk.effects import Effect
from canvas_sdk.effects.simple_api import JSONResponse, Response
from canvas_sdk.handlers.simple_api import SimpleAPI, StaffSessionAuthMixin, api


class UploadAPI(StaffSessionAuthMixin, SimpleAPI):
    @api.post("/upload", file_uploads="stored")
    def upload(self) -> list[Response | Effect]:
        part = self.request.form_data()["file"]
        if part.error:
            return [JSONResponse({"error": part.error}, status_code=HTTPStatus.BAD_GATEWAY)]

        # Pass part.key to an effect that accepts upload keys
        return [JSONResponse({"key": part.key})]
```

Pass each key to an effect from the plugin that uploaded the file, and upload a file of a type the effect accepts. When the effect is applied, Canvas copies the file to the record under a new name, so the uploader's filename isn't kept, and then deletes the upload. Use each key in one effect only.

The image keys on `Coverage` and `VisualExamFindingCommand` are optional, as is `image_upload_key` on a `PatientIdentificationCard` update. Setting one of these to `None` attaches no file and leaves any existing file in place. You can pass the key of a file input the user left empty without checking it first.

When you switch an existing route to `file_uploads="stored"`, check for files with `part.is_file()` rather than `isinstance(part, FileFormPart)`. A `StoredFilePart` is not a `FileFormPart`, so an `isinstance` check skips every file.

### Responses

Endpoint handlers may return zero or one response objects and any number of Effects. Handlers that
return multiple response objects will return a **500 Internal Server Error** response back to the
requester. If your endpoint does not provide a response object, then the requester will receive a
**204 No Content** response.

#### Response types

Several response types are provided for convenience:

* HTMLResponse
* JSONResponse
* PlainTextResponse
* Response (for returning raw content)

In addition to the response body, you can also specify the response status code and the response
headers.

```python
from http import HTTPStatus

from canvas_sdk.effects import Effect
from canvas_sdk.effects.simple_api import HTMLResponse, JSONResponse, PlainTextResponse, Response
from canvas_sdk.handlers.simple_api import APIKeyCredentials, SimpleAPIRoute


class MyAPI(SimpleAPIRoute):
    PATH = "/routes/hello-world"

    def authenticate(self, credentials: APIKeyCredentials) -> bool:
        ...

    def get(self) -> list[Response | Effect]:
        return [
            HTMLResponse(
                "<p>Hello world from my GET endpoint!</p>",
                status_code=HTTPStatus.OK,
                headers={"My-Header", "my header value"}
            )
        ]

    def post(self) -> list[Response | Effect]:
        return [
            JSONResponse(
                {"message": "Hello world from my POST endpoint!"},
                status_code=HTTPStatus.CREATED,
                headers={"My-Header", "my header value"}
            )
        ]

    def put(self) -> list[Response | Effect]:
        return [
            PlainTextResponse(
                "Hello world from my PUT endpoint!",
                status_code=HTTPStatus.ACCEPTED,
                headers={"My-Header", "my header value"}
            )
        ]

    def patch(self) -> list[Response | Effect]:
        return [
            Response(
                b'{"message": "Hello world from my PATCH endpoint!"}',
                status_code=HTTPStatus.NOT_MODIFIED,
                headers={"My-Header", "my header value"},
                content_type="application/json"
            )
        ]
```

When an `HTMLResponse` includes data from patients, integrations, or other external sources, build it with `render_to_string` and follow [Rendering untrusted data safely](/sdk/layout-effect/#rendering-untrusted-data-safely). Never include secrets in an HTML response.

#### Returning Effects

**SimpleAPI** endpoints can return any number of Effects just like any Canvas plugin; this is why
**SimpleAPI** endpoints return a list of items rather than just a single response object.

Any effects present in the list returned by an endpoint will be processed by your Canvas instance,
and the response object, if provided, will be sent back to the original requester.

### Asynchronous requests

By default, **SimpleAPI** requests are processed synchronously—the caller waits for the plugin to
finish executing before receiving a response. If you prefer an immediate acknowledgement instead,
include the `Prefer: respond-async` header in your request:

```bash
curl --location 'https://<instance-name>.canvasmedical.com/plugin-io/api/<plugin-name>/<route>' \
     --header 'Authorization: <api-key>' \
     --header 'Prefer: respond-async'
```

When this header is present, Canvas will return a **202 Accepted** response right away and continue
executing the plugin in the background. Any effects returned by the handler will still be processed
by your Canvas instance; however, no response body from the handler will be delivered to the caller.

Note that authentication failures and plugin-not-found errors are always returned synchronously,
regardless of this header.

### Authentication

Defining an `authenticate` method on your handler is required. By default, **SimpleAPI** handlers
will return a **401 Unauthorized** response if no `authenticate` method is defined. The
`authenticate` method should return `True` or `False` depending on whether the requester is
authenticated.

Please keep in mind that while setting plugins secrets on your instance is out of scope for this
guide, best practices would dictate that most `authenticate` methods would use these secrets to
authenticate credentials in a request (OAuth being a notable exception). Your secrets can be
accessed through the `secrets` attribute on the handler.

Additionally, to assist with adhering to security and cryptography best practices, the Python
`hashlib`, `hmac`, and `secrets` modules are available for use.

Examples of how to define `authenticate` methods for various authentication schemes are shown in the
next section, but if you are interested in something that is more "batteries included", please skip
ahead to the [Authentication mixins](#authentication-mixins) section below. The
[API key authentication mixin](#api-key-1) is a good choice that offers simplicity and good security
if you need something to get started.

#### Authentication schemes

The Canvas SDK can parse and validate the format of the Authentication header automatically for
several authentication schemes, but you must authenticate the credentials in your `authenticate`
method. You can specify which authentication scheme you want to use for your route or API in the
method signature of your `authenticate` method.

##### Basic

For Basic authentication, use `BasicCredentials`:

```python
from canvas_sdk.effects import Effect
from canvas_sdk.effects.simple_api import Response
from canvas_sdk.handlers.simple_api import BasicCredentials, SimpleAPIRoute


class MyAPI(SimpleAPIRoute):
    PATH = "/routes/hello-world"

    def authenticate(self, credentials: BasicCredentials) -> bool:
        provided_username = credentials.username
        provided_password = credentials.password

        # Validate provided username and password against a username and password in self.secrets
        ...

    def get(self) -> list[Response | Effect]:
        ...
```

##### Bearer

For Bearer authentication, use `BearerCredentials`:

```python
from canvas_sdk.effects import Effect
from canvas_sdk.effects.simple_api import Response
from canvas_sdk.handlers.simple_api import BearerCredentials, SimpleAPIRoute


class MyAPI(SimpleAPIRoute):
    PATH = "/routes/hello-world"

    def authenticate(self, credentials: BearerCredentials) -> bool:
        provided_token = credentials.token

        # Validate provided access token via OAuth
        ...

    def get(self) -> list[Response | Effect]:
        ...
```

##### API key

For API key authentication, use `APIKeyCredentials`:

```python
from canvas_sdk.effects import Effect
from canvas_sdk.effects.simple_api import Response
from canvas_sdk.handlers.simple_api import APIKeyCredentials, SimpleAPIRoute


class MyAPI(SimpleAPIRoute):
    PATH = "/routes/hello-world"

    def authenticate(self, credentials: APIKeyCredentials) -> bool:
        provided_api_key = credentials.key

        # Validate provided key against an API key in self.secrets
        ...

    def get(self) -> list[Response | Effect]:
        ...
```

##### Session

To authenticate using a logged-in user's session, use `SessionCredentials`:

```python
from canvas_sdk.effects import Effect
from canvas_sdk.effects.simple_api import Response
from canvas_sdk.handlers.simple_api import SessionCredentials, SimpleAPIRoute


class MyAPI(SimpleAPIRoute):
    PATH = "/routes/hello-world"

    def authenticate(self, credentials: SessionCredentials) -> bool:
        logged_in_user = credentials.logged_in_user

        # Structure looks like:
        # {
        #     "id": "abc123",
        #     "type": "Staff"
        # }
        # Where "type" is "Staff" or "Patient"
        # You could authenticate based on type or check to see if the
        # individual is in a particular group or team.
        ...


    def get(self) -> list[Response | Effect]:
        ...
```

Canvas builds the `credentials` object from the request and passes it to your route's `authenticate()` method. The type annotated on the parameter, `credentials: SessionCredentials`, tells Canvas which kind of credentials to build. `credentials` exists only inside `authenticate()`: your route's other methods, such as `get()`, read the same information from `self.request`, as shown below.

For a patient portal session, `credentials.logged_in_user["id"]` is the key of the patient whose chart the portal is open on, which isn't always the person signed in. With [family portal access](/sdk/patient-portal/#family-portal-access), a family member can have someone else's chart open, such as a parent on their child's chart. Then `logged_in_user` names the child, and `portal_access` (below) names the parent.

In a route, read the same values from the request: `self.request.headers["canvas-logged-in-user-id"]` is the patient whose chart is open, and `self.request.portal_access` tells you who is signed in. A family member's session reaches a route only when the route declares `PORTAL_ACCESS`; see [Family portal access](#family-portal-access).

```python
from canvas_sdk.effects import Effect
from canvas_sdk.effects.simple_api import JSONResponse, Response
from canvas_sdk.handlers.simple_api import PatientSessionAuthMixin, SimpleAPIRoute


class WhoIsHereAPI(PatientSessionAuthMixin, SimpleAPIRoute):
    PATH = "/routes/who-is-here"
    # Lets family members' sessions in, with no particular access required.
    PORTAL_ACCESS = {}

    def get(self) -> list[Response | Effect]:
        # The patient whose chart the portal is open on.
        patient_id = self.request.headers["canvas-logged-in-user-id"]
        access = self.request.portal_access
        return [
            JSONResponse(
                {
                    "patient_id": patient_id,
                    # True for a family member on someone else's chart.
                    "is_family_member": access.is_acting,
                    # The family member's CanvasUser dbid, or None for the patient themselves.
                    "family_member_user_id": access.acting_user_id,
                }
            )
        ]
```

`credentials.portal_access`, or `self.request.portal_access` in a route, tells you who is using the chart and how much they can do in each area of it, so your handler can match the access staff gave a family member or representative. It's a `PortalAccess` object.

| Attribute | Type | Description |
|---|---|---|
| `is_acting` | `bool` | `True` when a family member or representative, not the patient, is acting on the chart. |
| `acting_user_id` | `str` or `None` | The `dbid` of the family member's or representative's [CanvasUser](/sdk/data-canvasuser/#user), as a string. `None` when nobody else is acting on the chart, such as a patient on their own chart or a staff session. |
| `patient` | [Patient](/sdk/data-patient/#patient) or `None` | The patient whose chart the request acts on. |
| `actor` | [CanvasUser](/sdk/data-canvasuser/#user) or `None` | The login acting on the chart: the family member's or representative's, or on a patient's own chart, the patient's, so `actor` is `patient.user` there. |
| `grant` | [PortalAccessGrant](/sdk/data-portal-access-grant/) or `None` | The grant that gives `actor` the chart, with the contact it was given from and the levels staff gave. `None` on a patient's own chart. |

| Method | Returns | Description |
|---|---|---|
| `level(area)` | `PortalAccessLevel` | The session's level in one area: `"appointments"`, `"messaging"`, `"clinical"`, or `"billing"`. Another area name raises `ValueError`. |
| `allows(area, level)` | `bool` | `True` when the session's level in `area` is at least `level`. From lowest to highest, the levels are `PortalAccessLevel.NONE`, `PortalAccessLevel.VIEW`, and `PortalAccessLevel.ACT`. `level` can be a `PortalAccessLevel` or its value, such as `"view"`. |

This route lets in the patient, and a family member whose access includes at least viewing billing. Its `authenticate()` reads `credentials.portal_access` after the mixin's own check:

```python
from canvas_sdk.effects import Effect
from canvas_sdk.effects.simple_api import JSONResponse, Response
from canvas_sdk.handlers.simple_api import PatientSessionAuthMixin, SessionCredentials, SimpleAPIRoute


class BillingSummaryAPI(PatientSessionAuthMixin, SimpleAPIRoute):
    PATH = "/routes/billing-summary"
    # Serves family members that authenticate() accepts; it checks their access below.
    PORTAL_ACCESS = {}

    def authenticate(self, credentials: SessionCredentials) -> bool:
        # Canvas builds `credentials` from the request and passes it in here.
        if not super().authenticate(credentials):
            return False
        # The patient on their own chart has every level, so this checks family members.
        return credentials.portal_access.allows("billing", "view")

    def get(self) -> list[Response | Effect]:
        # `credentials` isn't available here; the request carries the same information.
        patient_id = self.request.headers["canvas-logged-in-user-id"]
        return [JSONResponse({"patient_id": patient_id})]
```

`patient`, `actor`, and `grant` are `None` for a session that isn't a patient's. Each is looked up the first time you read it and reused after that.

For a patient on their own chart, every area is `ACT`, and for a session that isn't a patient's, every area is `NONE`. When `acting_user_id` is set, each area has the level the family member or representative was given, and an area with no level or an unrecognized one is `NONE`. Levels compare in order from `NONE` to `ACT`, and `NONE` is falsy, so `if credentials.portal_access.level("billing"):` checks for any billing access. To serve family members and representatives from your routes, see [Family portal access](#family-portal-access).

##### Custom

It's also possible to create custom authentication schemes. There are two ways to do this.

The first way is to access authentication headers on the request object directly. If you wish to do
this, then you would define your authenticate method to take a `Credentials` object, and pull the
authentication values from the request headers:

```python
from canvas_sdk.effects import Effect
from canvas_sdk.effects.simple_api import Response
from canvas_sdk.handlers.simple_api import Credentials, SimpleAPIRoute


class MyAPI(SimpleAPIRoute):
    PATH = "/routes/hello-world"

    def authenticate(self, credentials: Credentials) -> bool:
        provided_api_key = self.request.headers["My-API-Key"]
        provided_app_key = self.request.headers["My-App-Key"]

        # Validate provided credentials against the credentials in self.secrets
        ...

    def get(self) -> list[Response | Effect]:
        ...
```

Another way to do this is by defining your own `Credentials` subclass which obtains the
authentication values out of the request headers:

```python
from canvas_sdk.effects import Effect
from canvas_sdk.effects.simple_api import Response
from canvas_sdk.handlers.simple_api import Credentials, SimpleAPIRoute
from canvas_sdk.handlers.simple_api.api import Request


class MyCredentials(Credentials):
    def __init__(self, request: Request) -> None:
        self.api_key = self.request.headers['My-API-Key']
        self.app_key = self.request.headers['My-App-Key']


class MyAPI(SimpleAPIRoute):
    PATH = "/routes/hello-world"

    def authenticate(self, credentials: MyCredentials) -> bool:
        provided_api_key = credentials.api_key
        provided_app_key = credentials.app_key

        # Validate provided credentials against the credentials in self.secrets
        ...

    def get(self) -> list[Response | Effect]:
        ...
```

#### Authentication mixins

The Canvas SDK offers several "batteries included" authentication mixins that you can use to
implement your authentication method. If you choose to use these, then the only action you must take
is to ensure that you set the appropriate secrets for your plugin on your instance.

Make sure you always list the mixin class to the left of the base class, which is **SimpleAPIRoute**
in the examples below.

##### Basic

If you want an implementation of Basic authentication, you can use the `BasicAuthMixin`. You will
need to declare the `simpleapi-basic-username` and `simpleapi-basic-password` secrets in your
manifest file, and then set the secrets on your instance after you deploy your plugin.

```python
from canvas_sdk.effects import Effect
from canvas_sdk.effects.simple_api import JSONResponse, Response
from canvas_sdk.handlers.simple_api import BasicAuthMixin, SimpleAPIRoute


class MyAPI(BasicAuthMixin, SimpleAPIRoute):
    PATH = "/routes/hello-world"

    def get(self) -> list[Response | Effect]:
        return [
            JSONResponse({"message": "Hello world!"})
        ]
```

##### API key

If you want an implementation of API key authentication, you can use the `APIKeyAuthMixin`. You will
need to declare the `simpleapi-api-key` secret in your manifest file, and then set the secret on
your instance after you deploy your plugin.

You can generate a secure, random API key like this:

```shell
python -c "import secrets; print(secrets.token_hex(16))"
```

Copy the output from that command, and set the `simpleapi-api-key` secret on your instance.

After you set your secret, you can use the `APIKeyAuthMixin`:

```python
from canvas_sdk.effects import Effect
from canvas_sdk.effects.simple_api import JSONResponse, Response
from canvas_sdk.handlers.simple_api import APIKeyAuthMixin, SimpleAPIRoute


class MyAPI(APIKeyAuthMixin, SimpleAPIRoute):
    PATH = "/routes/hello-world"

    def get(self) -> list[Response | Effect]:
        return [
            JSONResponse({"message": "Hello world!"})
        ]
```

##### Staff Session

If you want to ensure the visiting user is a logged in staff user, you can use
the `StaffSessionAuthMixin`. This makes no assertions about the particular
staff member, just that they are staff, and that they are logged in.

```python
from canvas_sdk.effects import Effect
from canvas_sdk.effects.simple_api import JSONResponse, Response
from canvas_sdk.handlers.simple_api import StaffSessionAuthMixin, SimpleAPIRoute


class MyAPI(StaffSessionAuthMixin, SimpleAPIRoute):
    PATH = "/routes/hello-world"

    def get(self) -> list[Response | Effect]:
        return [
            JSONResponse({"message": "Hello world!"})
        ]
```

##### Patient Session

If you want to ensure the visiting user is a logged in patient user, you can use
the `PatientSessionAuthMixin`. This makes no assertions about the particular
patient, just that they are a patient, and that they are logged in.

```python
from canvas_sdk.effects import Effect
from canvas_sdk.effects.simple_api import JSONResponse, Response
from canvas_sdk.handlers.simple_api import PatientSessionAuthMixin, SimpleAPIRoute


class MyAPI(PatientSessionAuthMixin, SimpleAPIRoute):
    PATH = "/routes/hello-world"

    def get(self) -> list[Response | Effect]:
        return [
            JSONResponse({"message": "Hello world!"})
        ]
```

`PatientSessionAuthMixin` checks that the session is a patient's. To also serve a family member or representative using the portal on a patient's chart, declare the access your routes need, as [Family portal access](#family-portal-access) describes.

#### Family portal access

With [family portal access](/sdk/patient-portal/#family-portal-access), a family member or representative uses the portal on a patient's chart with the access staff gave them in each area: appointments, messaging, clinical, and billing. To serve them from your API, declare the lowest access level your routes need in each area:

- `PORTAL_ACCESS` on the handler covers every route on it. On a `SimpleAPIRoute`, it covers every method.
- The `portal_access` argument of a route decorator, such as `@api.post`, replaces `PORTAL_ACCESS` for that route.

A route serves family members and representatives only when it has a declaration, from `PORTAL_ACCESS` or its own `portal_access`. They reach it when your `authenticate` method accepts them and they have at least the declared level in every area the declaration names. A declaration doesn't change how patients on their own chart, staff, and requests without a session are authenticated.

This handler serves family members who can view appointments and billing, and requires `ACT` access to billing to pay:

```python
from canvas_sdk.effects import Effect
from canvas_sdk.effects.simple_api import JSONResponse, Response
from canvas_sdk.handlers.simple_api import (
    PatientSessionAuthMixin,
    PortalAccessLevel,
    SimpleAPI,
    api,
)


class CopayAPI(PatientSessionAuthMixin, SimpleAPI):
    PREFIX = "/copay"
    PORTAL_ACCESS = {
        "appointments": PortalAccessLevel.VIEW,
        "billing": PortalAccessLevel.VIEW,
    }

    @api.get("/balance")
    def balance(self) -> list[Response | Effect]:
        return [
            JSONResponse({"balance": "0.00"})
        ]

    @api.post(
        "/pay",
        portal_access={
            "appointments": PortalAccessLevel.VIEW,
            "billing": PortalAccessLevel.ACT,
        },
    )
    def pay(self) -> list[Response | Effect]:
        return [
            JSONResponse({"message": "Payment started"})
        ]
```

A level can be a `PortalAccessLevel` or its value: `"none"`, `"view"`, or `"act"`. An unknown area or level raises a `PluginError` when the plugin loads.

To check access in your route instead, declare an empty mapping, `PORTAL_ACCESS = {}`. It serves every family member and representative your `authenticate` method accepts, and your route reads `self.request.portal_access`, the same [`PortalAccess`](#session) object as `credentials.portal_access`.

`logged_in_user["id"]` names the patient whose chart it is, and `portal_access.patient` is that patient. When `portal_access.acting_user_id` is set, attribute what the request does to `portal_access.actor`, not to the patient.

A family member can have different charts open in different browser tabs. A request that doesn't name a chart acts on the chart the session last chose, which can be another tab's. To keep a plugin page on the chart it shows, send that patient's key in the `X-Portal-Acting-For` header on every request the page makes. Your route can put the key in the page when it serves it, from `logged_in_user["id"]`. A page's [WebSocket connection](/sdk/handlers-simple-api-websocket/#connecting-from-a-patient-portal-page) names its chart in the URL instead.

The levels that `level()`, `allows()`, and `PORTAL_ACCESS` use are the ones Canvas sends with the request. Read `portal_access.grant` to show who was given access and what the grant allows:

```python
from canvas_sdk.effects import Effect
from canvas_sdk.effects.simple_api import JSONResponse, Response
from canvas_sdk.handlers.simple_api import PatientSessionAuthMixin, SimpleAPIRoute


class ChartBanner(PatientSessionAuthMixin, SimpleAPIRoute):
    PATH = "/chart-banner"
    PORTAL_ACCESS = {}

    def get(self) -> list[Response | Effect]:
        access = self.request.portal_access
        grant = access.grant
        relationship = None
        if grant:
            # The contact's relationship is its v3-RoleCode categories, such as "mother".
            relationship = [
                link.category.name
                for link in grant.contact.categories.filter(
                    category__system="http://terminology.hl7.org/CodeSystem/v3-RoleCode"
                )
            ]
        return [
            JSONResponse(
                {
                    "chart": access.patient.first_name,
                    "signed_in_as": access.actor.email,
                    "relationship": relationship,
                }
            )
        ]
```

## Acting as a Canvas user

By default, a SimpleAPI request isn't tied to a specific person, so any effects it
returns — such as creating, locking, or signing a note — are recorded as Canvas Bot
rather than a clinician.

To have a request run **as a specific Canvas staff member** — for example, so a note
is signed under the treating provider's name — call the endpoint with an access token
obtained through the
[Authorization Code flow](/api/customer-authentication#authorization-code). That flow
issues a token that represents the staff member who signed in and approved it. Send it
as a Bearer token in the `Authorization` header, and Canvas identifies the user from
the token and treats the request as coming from them, so any effects the handler
returns are attributed to that staff member.

```bash
curl --request POST \
  --url 'https://example.canvasmedical.com/plugin-io/api/my_plugin/note/<note-id>/sign' \
  --header 'Authorization: Bearer <access-token>'
```

In this example the note is signed and recorded in Canvas as signed by the staff
member who authorized the access token, not by Canvas Bot.

When `RESTRICT_NOTE_SIGNING_TO_PROVIDER` is turned on in Settings, only the note's
provider can lock, sign, or unlock it, and that includes the
[`lock()`](/sdk/effect-notes/#lock), [`sign()`](/sdk/effect-notes/#sign), and
[`unlock()`](/sdk/effect-notes/#unlock) effects a SimpleAPI handler returns:

- Get the access token from the staff member set as the note's provider, which is
  the `provider_id` given when the note is created.
- With a token from any other staff member, or a request that runs as Canvas Bot, the
  effect fails with `This note can only be signed by the provider.` For `lock()` and
  `unlock()`, the message says `locked` or `unlocked`.

## Common use cases

SimpleAPI is the supported way to react to external (non-Canvas) events and to
expose functionality that the FHIR API does not cover. A few recurring patterns:

<!-- source: discussion #536 -->
### Reacting to external events

Effects such as Protocol Cards can normally only be created in response to
internal Canvas events. To create one from an outside trigger, expose a
SimpleAPI endpoint that accepts the external request and returns the
corresponding effect. This makes SimpleAPI the supported entry point for any
workflow that needs to be initiated from outside of Canvas.

<!-- source: discussion #1164 -->
### Originating commands that have no FHIR resource

Many commands, such as HPI, Assessment, and Plan, have no FHIR resource, because
the standard has nothing at that level of detail. To write them from outside
Canvas, expose a SimpleAPI endpoint that originates the commands with the classes
in the [command module](/sdk/commands/). [`CommandAPI`](/sdk/handlers-simple-api-commands/)
builds such an endpoint for you: it reads the request body onto a command,
validates it, and writes the command to the note. Use `Command.objects` from the
data module to check for an existing command or to find one to edit.

<!-- source: discussion #708 -->
### Calling SimpleAPI from an external application

External applications, such as a Node.js service, integrate with Canvas by
calling the SimpleAPI endpoints you define in your plugin. Each endpoint returns
[effects](/sdk/effects/) that make the change in Canvas.

<!-- source: discussion #735 -->
### Creating or updating patients from a third-party webhook

To process a third-party webhook, such as a form submission, point it at a
SimpleAPI `POST` endpoint. Your handler controls how the incoming data maps onto
the patient, so it can transform fields, check them, and save values the FHIR API
can't, such as custom patient metadata. Build a [Patient effect](/sdk/effect-patient/)
from the request body, including any custom values in its `metadata`, and return
its `create()` or `update()`. The patient and their metadata are saved together.

<!-- source: discussion #1242 -->
### Serving plugin frontends without leaking secrets

If your plugin serves an HTML/JS UI (for example a vitals chart), do **not**
embed secrets or credentials in client-side JavaScript to call third-party APIs
directly. Instead, have your JavaScript call a SimpleAPI endpoint provided by the
same plugin and protected with the [staff session authentication mixin](#staff-session).
The plugin's Python code holds the secrets and makes the authenticated outbound
request. This works as long as the HTML/JS is served from the plugin. See the
[vitals visualizer example plugin](/sdk/example-vitals_visualizer_plugin/#vitals_visualizationhtml)
for a working implementation.

## Troubleshooting

<!-- source: discussion #858 -->
### A SimpleAPI endpoint returns 404

A 404 from an endpoint you believe is deployed usually means the plugin failed to
load at reload time even though the deploy appeared to succeed — a runtime error
when the plugins reload on the server. Keep two shells open: deploy in one and run
`canvas logs` in the other to catch the load failure (and the line number) as it
happens. Note also that the **plugin name cannot contain a hyphen** (`-`); use
underscores in both the plugin name and the class path, or routing will 404.

<!-- source: discussion #551 -->
### 503 responses when originating many commands

If you receive intermittent **503 No server is available** responses while issuing
many command requests, have your client retry with
[exponential backoff](https://en.wikipedia.org/wiki/Exponential_backoff#Rate_limiting).
To reduce the number of round trips, expose a SimpleAPI endpoint that originates
and commits each command in one effect with `originate(commit=True)`:

```python?partial=true
from canvas_sdk.commands import PlanCommand

# inside a SimpleAPI route; note_uuid identifies the target note
command = PlanCommand(note_uuid=note_uuid)

return [command.originate(commit=True)]
```

### 503 responses with a Retry-After header

A **503 Service Unavailable** response with an empty body and a `Retry-After: 5` header means
Canvas couldn't reach the plugin runner to authenticate the request, for example while the runner
restarts. Your handler's code didn't run. Have your client wait the number of seconds in
`Retry-After`, then send the request again.

When the plugin runner is running but no loaded plugin answers the request, Canvas
[returns a 404](#a-simpleapi-endpoint-returns-404) instead. This happens when the plugin isn't
installed, is disabled, or failed to load.
