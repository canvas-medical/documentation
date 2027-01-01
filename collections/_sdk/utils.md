---
title: "Utils"
---

## Making requests with Http

The Canvas SDK offers a helper class for completing HTTP calls.

```python
from canvas_sdk.utils import Http

http = Http()
```

**Parameters**:

| Name          | Type     | Required | Description                                                                                       |
| :------------ | :------- | :------- | :------------------------------------------------------------------------------------------------ |
| `base_url`    | _string_ | `false`  | The URL that each request's path is joined to.                                                    |
| `client_cert` | _string_ | `false`  | A PEM client certificate to present to `base_url` for mutual TLS. Requires `client_key`.          |
| `client_key`  | _string_ | `false`  | The unencrypted PEM private key for `client_cert`. Requires `client_cert`.                        |

With `base_url`, pass each method a path instead of a full URL. End `base_url` with `/` and leave the leading `/` off the path. A path with a leading `/`, or a `base_url` without a trailing `/`, resolves outside the base URL, and the request raises `ValueError`.

### Presenting a client certificate

Some APIs authenticate callers with a client certificate instead of a token, which is called mutual TLS. To call one, pass the certificate and its private key to `Http` as PEM strings. Store them as [sensitive variables](/sdk/secrets/) so they stay out of your plugin package and repository.

```python
from canvas_sdk.effects import Effect
from canvas_sdk.handlers import BaseHandler
from canvas_sdk.utils import Http


class VendorSync(BaseHandler):
    def compute(self) -> list[Effect]:
        http = Http(
            "https://api.vendor.example/v1/",
            client_cert=self.secrets["VENDOR_CLIENT_CERT"],
            client_key=self.secrets["VENDOR_CLIENT_KEY"],
        )

        # Sent to https://api.vendor.example/v1/patients with the client certificate.
        response = http.get("patients")
        ...
        return []
```

The client presents the certificate only to the scheme, host, and port of `base_url`, and verifies the server against public certificate authorities. Batched requests from the same client present it too.

- Pass `client_cert` and `client_key` together, with an `https` `base_url`. Otherwise, creating the client raises `ValueError`.
- The key must be unencrypted and must match the certificate. A key that doesn't match raises `ssl.SSLError` when you create the client.

### get

Sends a GET request.

**Parameters**:

| Name      | Type     | Required | Description                            |
| :-------- | :------- | :------- | :------------------------------------- |
| `url`     | _string_ | `true`   | The url of the request.                |
| `headers` | _dict_   | `false`  | The headers to include in the request. |

**Example**:

```python
from canvas_sdk.utils import Http

http = Http()
http.get("https://my-url.com/", headers={"Authorization": f"Bearer token"})
```

### post

Sends a POST request.

**Parameters**:

| Name      | Type               | Required | Description                            |
| :-------- | :----------------- | :------- | :------------------------------------- |
| `url`     | _string_           | `true`   | The url of the request.                |
| `headers` | _dict_             | `false`  | The headers to include in the request. |
| `json`    | _dict_             | `false`  | The json to include in the request.    |
| `data`    | _dict_ or _string_ | `false`  | The data to include in the request.    |

**Example**:

```python
from canvas_sdk.utils import Http

http = Http()
http.post(
    "https://my-url.com/",
    headers={"Authorization": f"Bearer token"},
    json={"post": "json"},
    data="this-is-my-data"
)
```

### put

Sends a PUT request.

**Parameters**:

| Name      | Type               | Required | Description                            |
| :-------- | :----------------- | :------- | :------------------------------------- |
| `url`     | _string_           | `true`   | The url of the request.                |
| `headers` | _dict_             | `false`  | The headers to include in the request. |
| `json`    | _dict_             | `false`  | The json to include in the request.    |
| `data`    | _dict_ or _string_ | `false`  | The data to include in the request.    |

**Example**:

```python
from canvas_sdk.utils import Http

http = Http()
http.put(
    "https://my-url.com/",
    headers={"Authorization": f"Bearer token"},
    json={"put": "json"},
    data="this-is-my-data"
)
```

### patch

Sends a PATCH request.

**Parameters**:

| Name      | Type               | Required | Description                            |
| :-------- | :----------------- | :------- | :------------------------------------- |
| `url`     | _string_           | `true`   | The url of the request.                |
| `headers` | _dict_             | `false`  | The headers to include in the request. |
| `json`    | _dict_             | `false`  | The json to include in the request.    |
| `data`    | _dict_ or _string_ | `false`  | The data to include in the request.    |

**Example**:

```python
from canvas_sdk.utils import Http

http = Http()
http.patch(
    "https://my-url.com/",
    headers={"Authorization": f"Bearer token"},
    json={"patch": "json"},
    data="this-is-my-data"
)
```

## Making concurrent requests with Http

There is an interface for executing HTTP requests in parallel.

The `batch_requests` method will execute the requests in parallel using multithreading, and return once all the requests
have completed.

The first parameter to the method is an iterable of `BatchableRequest` objects. These can be created with the following
helper functions:

```generic
batch_get
batch_post
batch_put
batch_patch
```

The parameters that these helper functions accept match what the corresponding single-request methods accept.

The `timeout` parameter allows for specifying a timeout value in seconds; if a request has not completed before the
timeout value, an error will be returned for that request. The maximum allowed value for `timeout` is 30 seconds. If
`timeout` is not specified, it will be set to the maximum value.

The return value will be a list of responses to the requests. The order of the return value will correspond to the order
of the provided requests.

**Parameters**:

| Name             | Type                         | Required | Description                   |
|:-----------------|:-----------------------------|:---------|:------------------------------|
| `batch_requests` | _Iterable[BatchableRequest]_ | `true`   | The list of batched requests. |
| `timeout`        | _integer_                    | `false`  | The timeout value in seconds. |

**Example**:

```python
from canvas_sdk.utils import Http, batch_get, batch_post, batch_put, batch_patch

http = Http()

requests = [
    batch_get("https://my-url.com/", headers={"Authorization": f"Bearer token"}),
    batch_post("https://my-url.com/", headers={"Authorization": f"Bearer token"}, json={"post": "json"}),
    batch_put("https://my-url.com/", headers={"Authorization": f"Bearer token"}, data="this-is-my-data"),
    batch_patch("https://my-url.com/", headers={"Authorization": f"Bearer token"}, json={"patch": "json"})
]

responses = http.batch_requests(requests, timeout=10)
```

## Generating PDFs

Plugin authors can generate PDFs using the `pdf_generator` client. There are two approaches: generating from a URL that serves HTML, or generating directly from an HTML string. Both methods upload the resulting PDF to S3 and return a presigned URL.

```python
from canvas_sdk.utils.pdf import pdf_generator
```

The client exposes only `from_url` and `from_html`. Direct HTTP methods (get, post, put, patch) are not available.

### from_url

Generates a PDF from a URL that returns HTML. The service fetches the HTML from the given URL, converts it to PDF, uploads it to S3, and returns a presigned URL.

**Parameters**:

| Name        | Type             | Required | Description                                                                       |
|:------------|:-----------------|:---------|:----------------------------------------------------------------------------------|
| `print_url` | _string_         | `true`   | The path to the HTML endpoint.                                                    |
| `auth`      | _PdfAuthRequest_ | `false`  | Credentials forwarded to the PDF service so it can fetch authenticated endpoints. |

**Returns**: `PdfUrlResponse | None` — `None` if PDF generation failed.

When using `from_url`, the PDF service fetches the HTML from your endpoint directly. If that endpoint requires authentication, the SimpleAPI serving the HTML should use [`BasicAuthMixin`](/sdk/handlers-simple-api-http/#authentication-mixins) and pass the credentials via `PdfAuthRequest`.

**Example**:

```python
from canvas_sdk.utils.pdf import PdfAuthRequest, pdf_generator

# The PDF service will fetch this endpoint to get the HTML.
# Because the endpoint uses BasicAuthMixin, we pass credentials
# so the service can authenticate on our behalf.
auth = PdfAuthRequest(
    username="user",
    password="password",
)

response = pdf_generator.from_url(
    print_url="plugin-io/api/my_plugin/printout/html?note_uuid=abc-123",
    auth=auth,
)

if response and response.url:
    # response.url is a presigned S3 URL to the generated PDF
    pdf_url = response.url
```

### from_html

Generates a PDF from a raw HTML string. Use this when you already have the HTML content and don't need the service to fetch it from a URL.

**Parameters**:

| Name      | Type     | Required | Description                  |
|:----------|:---------|:---------|:-----------------------------|
| `content` | _string_ | `true`   | The HTML content to convert. |

**Returns**: `PdfUrlResponse | None` — `None` if PDF generation failed.

**Example**:

```python
from canvas_sdk.templates import render_to_string
from canvas_sdk.utils.pdf import pdf_generator

html = render_to_string("templates/note_printout.html", {
    "patient_name": "Jane Doe",
    "note_type": "Office Visit",
})

response = pdf_generator.from_html(content=html)

if response and response.url:
    pdf_url = response.url
```

### PdfUrlResponse

Both methods return a `PdfUrlResponse` on success, or `None` on failure.

| Attribute | Type     | Description                            |
|:----------|:---------|:---------------------------------------|
| `url`     | _string_ | Presigned S3 URL to the generated PDF. |

### Choosing between the two methods

| Use case                                                                  | Method                              |
|:--------------------------------------------------------------------------|:------------------------------------|
| Plugin serves an HTML page via SimpleAPI that requires authentication     | `from_url` with `PdfAuthRequest`    |
| You already have the HTML string in memory (e.g. from `render_to_string`) | `from_html`                         |

## Sanitizing untrusted HTML

Content that comes from a patient or an integration, such as a patient portal message or a `POST /Communication` request, can contain HTML. If a plugin renders that HTML as-is, any script in it runs in the session of the staff member who views the page. Escaping the content prevents that, but it also shows formatting that staff wrote, such as bold text or lists, as literal tags.

`sanitize_html` keeps a small set of formatting markup and removes everything else. Use it whenever you render HTML from an untrusted source.

```python
from canvas_sdk.utils.html import sanitize_html

untrusted = '<p onclick="alert(1)">Can I refill <b>my</b> prescription?</p><script>alert(1)</script>'

safe = sanitize_html(untrusted)
# '<p>Can I refill <b>my</b> prescription?</p>'
```

**Parameters**:

| Name    | Type     | Required | Description               |
|:--------|:---------|:---------|:--------------------------|
| `value` | _string_ | `true`   | The HTML to sanitize.     |

**Returns**: `str` — the sanitized HTML.

The sanitizer keeps:

- The tags `p`, `br`, `b`, `strong`, `i`, `em`, `u`, `ul`, `ol`, `li`, `a`, `span`, and `div`.
- The `href` attribute on `a` tags, when the URL uses the `http`, `https`, or `mailto` scheme. Every link also gets `rel="noopener noreferrer"`.

The sanitizer removes:

- All other tags and attributes, including `style`, `class`, `id`, `title`, and event handlers such as `onclick`.
- Comments, and the contents of `script` and `style` tags.
- Link URLs that use any other scheme, such as `javascript:`, `data:`, or `vbscript:`. The link text stays.

Text is HTML-escaped, so `5 < 6` becomes `5 &lt; 6`.

### Using the template filter

In templates rendered with [`render_to_string`](/sdk/layout-effect/#custom-html-and-django-templates), use the builtin `sanitize_html` filter. You don't need a `{% raw %}{% load %}{% endraw %}` tag.

{% raw %}
```html
<span class="message-text-content">{{ msg.text|sanitize_html }}</span>
```
{% endraw %}

The filter marks its output as safe, so don't add `|safe`. A `None` value renders as an empty string.

For the other rules on rendering untrusted data in templates, such as passing data to JavaScript, see [Rendering untrusted data safely](/sdk/layout-effect/#rendering-untrusted-data-safely).

## Making requests to the Ontologies service

Plugin authors can make requests to our Ontologies service using the
`ontologies_http` wrapper.

In addition to the `json()` method of the response, which you'll use to access
the response itself, you can also access the `status_code` to verify that the
request was succcessful.

> **Use these endpoints for chart-parity lookups.** The medication and allergen
> search endpoints below back the autocompletes providers use in the chart. Use
> them — not the FHIR `/Medication` or `/Allergen` search endpoints — when you
> need a code that will resolve when used in a command. FHIR `/Medication` and
> `/Allergen` search different, narrower interoperability catalogs and can return
> codes the chart can't resolve (or omit ones it can); a code returned by the
> endpoints below resolves consistently with what the picker shows.

> **Tip:** The Medical Software Foundation's [`coding_lookup`](https://github.com/Medical-Software-Foundation/canvas/tree/main/data-migrations/data_migrations/plugins/coding_lookup) reference plugin wraps the medication and allergen lookups below as ready-made SimpleAPI endpoints (`/medication_search`, `/allergy_search`) returning a clean `{count, results}` shape. Install it as-is, or use it as a template for calling `ontologies_http` from your own plugin.

### Searching for medications

Plugin authors can search for medications by NDC code, RxNorm RXCUI, FDB code, or full-text search.

#### `fdb_code`

Elsewhere in the SDK there are commands that take an `fdb_code` or `new_fdb_code`, some examples being [`AdjustPrescriptionCommand`](/sdk/commands/#adjustprescription), [`MedicationStatementCommand`](/sdk/commands/#medicationstatement),  [`PrescribeCommand`](/sdk/commands/#prescribe), and [`RefillCommand`](/sdk/commands/#refill). The value to be sent as the `fdb_code` is returned in the search payloads below as the `med_medication_id`.

#### `GET /fdb/grouped-medication/` — text and RxNorm search

**Used by:** [Prescribe](/sdk/commands/#prescribe), [MedicationStatement](/sdk/commands/#medicationstatement), and [Refill](/sdk/commands/#refill) (`fdb_code`), and [Adjust Prescription](/sdk/commands/#adjustprescription) (`new_fdb_code`).

Search the medication catalog by full-text query or exact RxNorm RXCUI. Query parameters:

| Parameter      | Type            | Description                                                              |
|----------------|-----------------|--------------------------------------------------------------------------|
| `search`       | string          | Full-text search over the medication name, description, and synonyms.    |
| `rxnorm_rxcui` | string or int   | Match a specific RxNorm RXCUI.                                           |
| `limit`        | int             | Optional. Maximum number of results. Defaults to 100.                    |

```python
from urllib.parse import urlencode
from canvas_sdk.utils.http import ontologies_http

# full-text search of the medication name, description, and synonyms
response_json = ontologies_http.get_json(
    f"/fdb/grouped-medication/?{urlencode({'search': 'tylenol'})}"
).json()

# search by a specific RxNorm RXCUI (same response shape)
response_json = ontologies_http.get_json(
    f"/fdb/grouped-medication/?{urlencode({'rxnorm_rxcui': 313782})}"
).json()
```

A `search` returns the closest name matches first. The ontologies service orders every match before it applies `limit`, so a short page still holds the best matches. Results come in this order:

1. Medications whose name starts with the first word of the search and has a word that starts with each of the other words. For `atorvastatin`, this is the generic atorvastatin products. A search for `atorva 20` finds the 20 mg atorvastatin tablets this way.
2. Medications whose name has a word that starts with each word of the search, but starts with something else. For `atorvastatin`, this is combination products such as amlodipine-atorvastatin.
3. Medications that match through another name the medication catalog lists for them, such as a brand name. For `atorvastatin`, this is the Lipitor products.

Hyphens, slashes, and percent signs separate words in the search, and the name is compared after the same cleanup as the search. So `hydrocodone-acetaminophen` matches the name `hydrocodone 5 mg-acetaminophen 325 mg tablet`, and `levetiracetam 1000` matches `levetiracetam 1,000 mg tablet`.

Within each group, shorter names come first, then names in alphabetical order. The `search_rank` in each result doesn't set this order. Without `search`, results come shortest name first.

The response contains a `results` list; each entry looks like:

```json
{
  "results": [
    {
      "description_and_quantity": "Athenol 325 mg tablet",
      "med_medication_id": 436095,
      "search_rank": 0.082745634,
      "search_terms": "Athenol 325 mg tablet|ACETAMINOPHEN ORAL|...|TYLENOL|...",
      "med_medication_description": "Athenol 325 mg tablet",
      "clinical_quantities": [
        {
          "erx_quantity": "1.0000000",
          "representative_ndc": "11822317640",
          "clinical_quantity_description": "tablet",
          "erx_ncpdp_script_quantity_qualifier_code": "C48542",
          "erx_ncpdp_script_quantity_qualifier_description": "Tablet"
        }
      ],
      "etc_path_id": [3645, 574, 578, 577],
      "etc_path_name": [
        "Analgesic, Anti-inflammatory or Antipyretic",
        "Analgesic, Anti-inflammatory or Antipyretic - Non-Opioid",
        "Analgesic or Antipyretic Non-Opioid and Combinations",
        "Analgesic or Antipyretic Non-Opioid"
      ],
      "rxnorm_rxcui": "313782"
    }
  ]
}
```

Each result's `clinical_quantities` array supplies the values for a [`ClinicalQuantity`](/sdk/commands/#clinicalquantity) on prescribe commands — `representative_ndc`, `erx_ncpdp_script_quantity_qualifier_code` → `ncpdp_quantity_qualifier_code`, and `clinical_quantity_description` → `description`.

#### `GET /fdb/grouped-medication/{med_medication_id}/` — look up by FDB code

Fetch one or more medications by FDB code. Pass a single `med_medication_id`, or a comma-separated list of ids, as the path segment.

| Parameter                   | Type                          | Description                        |
|-----------------------------|-------------------------------|------------------------------------|
| `med_medication_id` (path)  | int, or comma-separated ints  | One or more FDB medication ids.    |

```python
from canvas_sdk.utils.http import ontologies_http

# single FDB code
response_json = ontologies_http.get_json("/fdb/grouped-medication/123456/").json()

# multiple FDB codes
med_medication_ids = ["123456", "123457"]
response_json = ontologies_http.get_json(
    f"/fdb/grouped-medication/{','.join(med_medication_ids)}/"
).json()
```

Returns the same full `results` shape as the text/RxNorm search above — each entry includes every field, including `clinical_quantities`:

```json
{
  "results": [
    {
      "description_and_quantity": "Athenol 325 mg tablet",
      "med_medication_id": 123456,
      "search_terms": "Athenol 325 mg tablet|ACETAMINOPHEN ORAL|...|TYLENOL|...",
      "med_medication_description": "Athenol 325 mg tablet",
      "clinical_quantities": [
        {
          "erx_quantity": "1.0000000",
          "representative_ndc": "11822317640",
          "clinical_quantity_description": "tablet",
          "erx_ncpdp_script_quantity_qualifier_code": "C48542",
          "erx_ncpdp_script_quantity_qualifier_description": "Tablet"
        }
      ],
      "etc_path_id": [3645, 574, 578, 577],
      "etc_path_name": [
        "Analgesic, Anti-inflammatory or Antipyretic",
        "Analgesic, Anti-inflammatory or Antipyretic - Non-Opioid",
        "Analgesic or Antipyretic Non-Opioid and Combinations",
        "Analgesic or Antipyretic Non-Opioid"
      ],
      "rxnorm_rxcui": "313782"
    }
  ]
}
```

#### `GET /fdb/ndc-to-medication/{ndc}/` — look up by NDC

Resolve a single NDC to its medication.

| Parameter    | Type   | Description             |
|--------------|--------|-------------------------|
| `ndc` (path) | string | The NDC to resolve.     |

```python
from canvas_sdk.utils.http import ontologies_http

response_json = ontologies_http.get_json("/fdb/ndc-to-medication/76420037215/").json()
```

The response is a single medication object:

```json
{
  "description_and_quantity": "Aphen 325 mg tablet",
  "med_medication_id": 572345,
  "search_terms": "Aphen 325 mg tablet|APHEN 325 MG TABLET|ACETAMINOPHEN 325 MG TABLET",
  "med_medication_description": "Aphen 325 mg tablet",
  "clinical_quantities": [
    {
      "erx_quantity": "1.0000000",
      "representative_ndc": "76420037215",
      "clinical_quantity_description": "tablet",
      "erx_ncpdp_script_quantity_qualifier_code": "C48542",
      "erx_ncpdp_script_quantity_qualifier_description": "Tablet"
    }
  ],
  "etc_path_id": [3645, 574, 578, 577],
  "etc_path_name": [
    "Analgesic, Anti-inflammatory or Antipyretic",
    "Analgesic, Anti-inflammatory or Antipyretic - Non-Opioid",
    "Analgesic or Antipyretic Non-Opioid and Combinations",
    "Analgesic or Antipyretic Non-Opioid"
  ],
  "rxnorm_rxcui": "313782"
}
```

#### `GET /fdb/ndcs-to-medications/{ndcs}/` — look up by multiple NDCs

Resolve several NDCs at once. Pass a comma-separated list of NDCs as the path segment.

| Parameter     | Type                       | Description             |
|---------------|----------------------------|-------------------------|
| `ndcs` (path) | comma-separated strings    | The NDCs to resolve.    |

```python
from canvas_sdk.utils.http import ontologies_http

response_json = ontologies_http.get_json(
    "/fdb/ndcs-to-medications/76420037215,11822317640/"
).json()
```

The response is a dictionary keyed by NDC; each value is the full medication object (same shape as the single-NDC lookup above), including `clinical_quantities`:

```json
{
  "76420037215": {
    "description_and_quantity": "Aphen 325 mg tablet",
    "med_medication_id": 572345,
    "search_terms": "Aphen 325 mg tablet|APHEN 325 MG TABLET|ACETAMINOPHEN 325 MG TABLET",
    "med_medication_description": "Aphen 325 mg tablet",
    "clinical_quantities": [
      {
        "erx_quantity": "1.0000000",
        "representative_ndc": "76420037215",
        "clinical_quantity_description": "tablet",
        "erx_ncpdp_script_quantity_qualifier_code": "C48542",
        "erx_ncpdp_script_quantity_qualifier_description": "Tablet"
      }
    ],
    "etc_path_id": [3645, 574, 578, 577],
    "etc_path_name": [
      "Analgesic, Anti-inflammatory or Antipyretic",
      "Analgesic, Anti-inflammatory or Antipyretic - Non-Opioid",
      "Analgesic or Antipyretic Non-Opioid and Combinations",
      "Analgesic or Antipyretic Non-Opioid"
    ],
    "rxnorm_rxcui": "313782"
  },
  "11822317640": {
    "description_and_quantity": "Athenol 325 mg tablet",
    "med_medication_id": 436095,
    "search_terms": "Athenol 325 mg tablet|ACETAMINOPHEN ORAL|...|TYLENOL|...",
    "med_medication_description": "Athenol 325 mg tablet",
    "clinical_quantities": [
      {
        "erx_quantity": "1.0000000",
        "representative_ndc": "11822317640",
        "clinical_quantity_description": "tablet",
        "erx_ncpdp_script_quantity_qualifier_code": "C48542",
        "erx_ncpdp_script_quantity_qualifier_description": "Tablet"
      }
    ],
    "etc_path_id": [3645, 574, 578, 577],
    "etc_path_name": [
      "Analgesic, Anti-inflammatory or Antipyretic",
      "Analgesic, Anti-inflammatory or Antipyretic - Non-Opioid",
      "Analgesic or Antipyretic Non-Opioid and Combinations",
      "Analgesic or Antipyretic Non-Opioid"
    ],
    "rxnorm_rxcui": "313782"
  }
}
```

**Codes that resolve vs. free text.** A `med_medication_id` returned above resolves cleanly when passed as an `fdb_code` to a command. Some FDB entries — for example the `THSC …`-prefixed results the FHIR `/Medication` search can return — are not in this catalog and will render with a **blank medication name** if used. To record a historical or non-catalog medication as free text instead, pass a `Coding` with `system=CodeSystems.UNSTRUCTURED` (its `display` is used as-is) — see [MedicationStatement](/sdk/commands/#medicationstatement).

#### `GET /fdb/routed-medication/` — search dose-agnostic medications

A routed medication is a drug name and route with no strength or dose form, such as "warfarin oral". Search routed medications when you know what a patient takes but not the dose, for example to screen a medication reported on an intake form for drug–drug and drug–allergy interactions. The search returns only active routed medications, shortest description first. Query parameters:

| Parameter | Type   | Description                                              |
|-----------|--------|----------------------------------------------------------|
| `search`  | string | Full-text search over the routed medication description. |
| `code`    | string | Optional. A `med_routed_medication_id` to look up.       |
| `limit`   | int    | Optional. Maximum number of results.                     |

```python
from urllib.parse import urlencode
from canvas_sdk.utils.http import ontologies_http

response_json = ontologies_http.get_json(
    f"/fdb/routed-medication/?{urlencode({'search': 'warfarin'})}"
).json()
```

The response contains a `results` list:

```json
{
  "results": [
    {
      "med_routed_medication_id": 3949,
      "med_routed_medication_description": "warfarin oral"
    }
  ]
}
```

To check that an id names an active routed medication, for example before you chart a code received from another system, pass it as `code`. The `results` list then holds that one routed medication, or is empty when the id doesn't match an active routed medication:

```python
from urllib.parse import urlencode
from canvas_sdk.utils.http import ontologies_http

response_json = ontologies_http.get_json(
    f"/fdb/routed-medication/?{urlencode({'code': '3949'})}"
).json()
is_known = any(
    row["med_routed_medication_id"] == 3949 for row in response_json["results"]
)
```

A `med_routed_medication_id` is not a `med_medication_id`, so don't pass it as an `fdb_code` to a command. To screen a routed medication, send its id with the `FDB_ROUTED_MED` coding type, as [Screening for drug–allergy interactions](#screening-for-drugallergy-interactions) and [Screening for drug–drug interactions](#screening-for-drugdrug-interactions) describe.

### Searching for allergens

Plugin authors can search the allergen catalog — the same catalog behind the chart's allergen autocomplete — by full-text or by RxNorm code.

#### `GET /fdb/allergy` — full-text search

**Used by:** [Allergy](/sdk/commands/#allergy) (`allergy` — the allergen `concept_id` + `concept_type`).

Full-text search of the allergen catalog. Query parameters:

| Parameter                                  | Type   | Description                                                |
|--------------------------------------------|--------|------------------------------------------------------------|
| `dam_allergen_concept_id_description__fts` | string | Full-text search over the allergen concept description.    |

```python
from urllib.parse import urlencode
from canvas_sdk.utils.http import ontologies_http

response_json = ontologies_http.get_json(
    f"/fdb/allergy?{urlencode({'dam_allergen_concept_id_description__fts': 'chocolate'})}"
).json()
```

The response contains a `results` list of allergen concepts:

```json
{
  "results": [
    {
      "dam_allergen_concept_id": 19561,
      "dam_allergen_concept_id_description": "chocolate",
      "concept_type": "ingredient"
    }
  ]
}
```

#### `GET /fdb/allergen` — RxNorm lookup

Look up allergen concepts mapped to an external code. Query parameters:

| Parameter | Type   | Description                                                                       |
|-----------|--------|-----------------------------------------------------------------------------------|
| `code`    | string | The external code to match, in `{system}\|{code}` form — e.g. `rxnorm\|217013`.   |

```python
from urllib.parse import urlencode
from canvas_sdk.utils.http import ontologies_http

response_json = ontologies_http.get_json(
    f"/fdb/allergen?{urlencode({'code': 'rxnorm|217013'})}"
).json()
```

Each result carries the FDB vocabulary type and id:

```json
{
  "results": [
    {
      "evd_fdb_vocabulary_type_identifier": 104,
      "imk_fdb_vocabulary_no_identifier": 19561,
      "imk_fdb_vocabulary_description": "chocolate"
    }
  ]
}
```

#### `GET /fdb/allergy/` — look up by concept id

Resolve a specific allergen concept by id — for example, to confirm a stored allergy. Query parameters:

| Parameter                      | Type | Description                                                                     |
|--------------------------------|------|---------------------------------------------------------------------------------|
| `dam_allergen_concept_id`      | int  | The FDB allergen concept id.                                                    |
| `dam_allergen_concept_id_type` | int  | The allergen category — `1` (allergy group), `2` (medication), or `6` (ingredient). |

```python
from urllib.parse import urlencode
from canvas_sdk.utils.http import ontologies_http

response_json = ontologies_http.get_json(
    f"/fdb/allergy/?{urlencode({'dam_allergen_concept_id': 19561, 'dam_allergen_concept_id_type': 6})}"
).json()
```

Returns a `results` list containing the matching allergen concept (same fields as the full-text search above):

```json
{
  "results": [
    {
      "dam_allergen_concept_id": 19561,
      "dam_allergen_concept_id_description": "chocolate",
      "concept_type": "ingredient"
    }
  ]
}
```

#### Mapping results to `AllergyCommand`

To record one of these on a patient, pass the concept id and its type to [`AllergyCommand`](/sdk/commands/#allergy) as `concept_id` and `concept_type`. The catalog's allergen type maps to the command's category as follows:

| Allergen type | `concept_type` (text search) | FDB vocabulary type (RxNorm search) | `AllergyCommand` category |
|---------------|------------------------------|-------------------------------------|---------------------------|
| Allergy group | `allergy group`              | `110`                               | `1`                       |
| Medication    | `medication`                 | `1`                                 | `2`                       |
| Ingredient    | `ingredient`                 | `104`                               | `6`                       |

For example, an allergy to chocolate is ingredient concept `19561` → category `6`.

### Looking up clinical codes

Beyond medications and allergens, the ontologies service resolves coded concepts that back several commands — ICD-10 conditions and CVX immunizations. (SNOMED concept searches are under [Searching clinical concepts](#searching-clinical-concepts).)

#### `GET /icd/condition/` — ICD-10 conditions

**Used by:** [Diagnose](/sdk/commands/#diagnose) (`icd10_code`), [Assess](/sdk/commands/#assess) (`icd10_code`), [Medical History](/sdk/commands/#medicalhistory) (`past_medical_history`), [Prescribe](/sdk/commands/#prescribe), [Refill](/sdk/commands/#refill), and [Adjust Prescription](/sdk/commands/#adjustprescription) (`icd10_codes` the patient doesn't have charted as an active condition), and the `diagnosis_codes` fields on [Refer](/sdk/commands/#refer), [Imaging Order](/sdk/commands/#imagingorder), and other diagnosis-code commands.

Search ICD-10 conditions by text, or resolve a specific code. This backs the condition/diagnosis autocompletes on commands such as [Diagnose](/sdk/commands/#diagnose), [Assess](/sdk/commands/#assess), and [Medical History](/sdk/commands/#medicalhistory). Query parameters:

| Parameter        | Type   | Description                                                                                          |
|------------------|--------|------------------------------------------------------------------------------------------------------|
| `search`         | string | Full-text search over ICD-10 conditions. A code or code prefix, with or without dots, matches by code. |
| `icd10_code`     | string | Resolve one exact ICD-10 code instead of searching. Pass the code without dots (`E119`).              |
| `icd10_code__in` | string | Resolve several exact ICD-10 codes in one request. Pass a comma-separated list without dots (`E784,E7841`). |
| `date`           | string | Optional. `YYYY-MM-DD`; returns only codes effective on that date.                                   |
| `limit`          | int    | Optional. Number of results per page. Defaults to 1000.                                              |
| `page`           | int    | Optional. Page number to return, starting at 1.                                                      |

```python
from urllib.parse import urlencode
from canvas_sdk.utils.http import ontologies_http

# full-text search
response_json = ontologies_http.get_json(
    f"/icd/condition/?{urlencode({'search': 'type 2 diabetes'})}"
).json()

# resolve a specific code
response_json = ontologies_http.get_json(
    f"/icd/condition/?{urlencode({'icd10_code': 'E119'})}"
).json()

# resolve several codes in one request
codes = ["E784", "E7841", "E119"]
response_json = ontologies_http.get_json(
    f"/icd/condition/?{urlencode({'icd10_code__in': ','.join(codes)})}"
).json()
```

A `search` returns the closest matches first. The ontologies service ranks every match before it applies `limit`, so a short page still holds the best matches. Each search result carries a `match_tier` that says how it matched, lowest first:

| `match_tier` | The result matched because                                                              |
|--------------|-----------------------------------------------------------------------------------------|
| `1`          | Its ICD-10 code is the code searched for (`E11.9` or `E119` finds `E119`).                |
| `2`          | Its ICD-10 code starts with the code searched for.                                       |
| `3`          | Its ICD-10 text is the search term.                                                      |
| `4`          | Its ICD-10 text starts with the search term, or has a word starting with each word of the search. |
| `5`          | One of its mapped SNOMED terms is the search term or starts with it.                     |
| `6`          | It matched the full-text search some other way.                                          |

Within a tier, shorter ICD-10 text comes first. A shorthand counts as the term it expands to, so `htn` ranks results the way `hypertension` does. Lookups with `icd10_code` or `icd10_code__in` aren't ranked, and their `match_tier` is `null`.

Returns a page of matching conditions in `results`, with the total match count in `count`:

```json
{
  "count": 1,
  "next": null,
  "previous": null,
  "results": [
    {
      "icd10_code": "E119",
      "icd10_text": "Type 2 diabetes mellitus without complications",
      "snomed_concept_id": "44054006",
      "preferred_snomed_term": "Type 2 diabetes mellitus",
      "end_effective_date": null
    }
  ]
}
```

Each result's `end_effective_date` is the last day that result is valid (`YYYY-MM-DD`), or `null` while the result is current. A `date` on the end date still returns the result.

One code can return several results:

- One result for each SNOMED mapping.
- An end-dated result for each earlier period. A release that changes a code's description, or brings back a code an earlier release retired, adds a result and keeps the earlier one.

A code is retired only when every result for it has an end date. To find charted conditions that still carry a retired code, look up their codes with `icd10_code__in` and leave out `date`, which would drop retired codes from the results. A code that doesn't exist returns no result.

When `next` isn't `null`, more results remain. Request the next `page` with the same parameters until `next` is `null`. Searches and code lookups return results in a fixed order, so paging through them returns each result once.

To get every retired code at once instead of checking codes you already have, use [`GET /icd/retired/`](#get-icdretired-retired-icd-10-codes).

#### `GET /icd/retired/`: retired ICD-10 codes

List every retired ICD-10 code with the last day it was valid. Use the list to find records that still carry a code a yearly ICD-10-CM update retired.

A code is listed when every result [`GET /icd/condition/`](#get-icdcondition--icd-10-conditions) returns for it has an end date. A code that an earlier release retired and a later release brought back has a current result, so it isn't listed. Query parameters:

| Parameter | Type | Description                                                  |
|-----------|------|--------------------------------------------------------------|
| `limit`   | int  | Optional. Number of codes per page. Defaults to 1000.        |
| `page`    | int  | Optional. Page number to return, starting at 1.              |

```python
from urllib.parse import urlencode
from canvas_sdk.utils.http import ontologies_http

# map each retired code to its last valid day
last_valid_day = {}
page = 1
while True:
    response_json = ontologies_http.get_json(
        f"/icd/retired/?{urlencode({'limit': 5000, 'page': page})}"
    ).json()
    for result in response_json["results"]:
        last_valid_day[result["icd10_code"]] = result["end_effective_date"]
    if response_json["next"] is None:
        break
    page += 1
```

Returns a page of retired codes in `results`, sorted by code, with the total number of retired codes in `count`:

```json
{
  "count": 1,
  "next": null,
  "previous": null,
  "results": [
    {
      "icd10_code": "E784",
      "end_effective_date": "2018-09-30"
    }
  ]
}
```

Each result lists one code once, without dots. Its `end_effective_date` is the last day the code was valid (`YYYY-MM-DD`): the latest end date among the code's results from `GET /icd/condition/`. Because the list is sorted by code, paging through it returns each code once.

#### `GET /cpt/immunization/` — search immunizations

**Used by:** [Immunization Statement](/sdk/commands/#immunizationstatement) (`cvx_code` / `cpt_code`).

Search vaccines by name or code. Query parameters:

| Parameter      | Type   | Description                                           |
|----------------|--------|-------------------------------------------------------|
| `name_or_code` | string | A vaccine code, or a text fragment of its name.       |
| `cvx_code`     | string | Optional. Filter to a specific CVX code.              |

```python
from urllib.parse import urlencode
from canvas_sdk.utils.http import ontologies_http

response_json = ontologies_http.get_json(
    f"/cpt/immunization/?{urlencode({'name_or_code': 'influenza'})}"
).json()
```

The response contains a `results` list of matching vaccines:

```json
{
  "results": [
    {
      "medium_name": "influenza, injectable, quadrivalent",
      "cpt_code": "90686",
      "cvx_code": "150",
      "cvx_description": "Influenza, injectable, quadrivalent"
    }
  ]
}
```

### Searching clinical concepts

These endpoints back the concept autocompletes on several commands. Each returns a `results` list of matching concepts.

#### `GET /snomed/family-history/` — family-history conditions

**Used by:** [Family History](/sdk/commands/#familyhistory) (`family_history`).

Search SNOMED family-history conditions. Results list each concept once, by its shortest matching term, and shortest terms come first.

| Parameter | Type   | Description                                        |
|-----------|--------|----------------------------------------------------|
| `search`  | string | Full-text search over family-history conditions.   |
| `limit`   | int    | Optional. Maximum number of results.               |

```python
from urllib.parse import urlencode
from canvas_sdk.utils.http import ontologies_http

response_json = ontologies_http.get_json(
    f"/snomed/family-history/?{urlencode({'search': 'diabetes'})}"
).json()
```

The response contains a `results` list of SNOMED concepts:

```json
{
  "results": [
    {
      "concept_id": "73211009",
      "term": "Diabetes mellitus"
    }
  ]
}
```

#### `GET /snomed/family-relation/` — family relationships

**Used by:** [Family History](/sdk/commands/#familyhistory) (`relative`).

Search SNOMED family relationships (mother, father, sibling, …).

| Parameter         | Type   | Description                                                  |
|-------------------|--------|--------------------------------------------------------------|
| `term__icontains` | string | Case-insensitive substring match on the relationship term.   |

Results are ordered by term length, shortest first, so an exact match comes before longer terms that contain it. For example, `sister` returns Sister before Half-sister.

```python
from urllib.parse import urlencode
from canvas_sdk.utils.http import ontologies_http

response_json = ontologies_http.get_json(
    f"/snomed/family-relation/?{urlencode({'term__icontains': 'mother'})}"
).json()
```

The response contains a `results` list of SNOMED concepts:

```json
{
  "results": [
    {
      "concept_id": "72705000",
      "term": "Mother"
    }
  ]
}
```

#### `GET /snomed/instruction/` — instructions

**Used by:** [Instruct](/sdk/commands/#instruct) (`coding`).

Search SNOMED instructions. Results list each concept once, by its shortest matching term, and shortest terms come first.

| Parameter         | Type   | Description                                                 |
|-------------------|--------|-------------------------------------------------------------|
| `term__icontains` | string | Case-insensitive substring match on the instruction term.   |

```python
from urllib.parse import urlencode
from canvas_sdk.utils.http import ontologies_http

response_json = ontologies_http.get_json(
    f"/snomed/instruction/?{urlencode({'term__icontains': 'physical therapy'})}"
).json()
```

The response contains a `results` list of SNOMED concepts:

```json
{
  "results": [
    {
      "concept_id": "229065009",
      "term": "Physical therapy"
    }
  ]
}
```

#### `GET /snomed/procedures/` — surgical-history procedures

**Used by:** [Surgical History](/sdk/commands/#surgicalhistory) (`past_surgical_history`).

Search SNOMED procedures. Results list each concept once, by its shortest matching term, and shortest terms come first.

| Parameter | Type   | Description                            |
|-----------|--------|----------------------------------------|
| `search`  | string | Full-text search over procedures.      |
| `limit`   | int    | Optional. Maximum number of results.   |

```python
from urllib.parse import urlencode
from canvas_sdk.utils.http import ontologies_http

response_json = ontologies_http.get_json(
    f"/snomed/procedures/?{urlencode({'search': 'appendectomy'})}"
).json()
```

The response contains a `results` list of SNOMED concepts:

```json
{
  "results": [
    {
      "concept_id": "80146002",
      "term": "Appendectomy"
    }
  ]
}
```

### Searching patient education monographs

FDB patient education monographs are the drug leaflets that the [Educational Material](/sdk/data-educational-material/#educationalmaterial) command offers for medications. A record whose `article_id` is `fdb:<monograph id>` holds one of these monographs.

#### `GET /fdb/patient-education-monograph/`

Search monographs by drug title or brand name.

| Parameter | Type   | Description                                                            |
|-----------|--------|------------------------------------------------------------------------|
| `_text`   | string | Case-insensitive substring match on the monograph title or brand names. A term shorter than three characters returns an empty list. |
| `limit`   | int    | Optional. Maximum number of results, an integer from 1 to 50. Defaults to 20. Any other value returns a 400 status. |

Monographs whose title starts with the term come first. Monographs whose title contains the term elsewhere follow, then those that match only on a brand name. Each group is sorted alphabetically by title, and `limit` applies after this ordering.

```python
from urllib.parse import urlencode
from canvas_sdk.utils.http import ontologies_http

response_json = ontologies_http.get_json(
    f"/fdb/patient-education-monograph/?{urlencode({'_text': 'zoloft'})}"
).json()
```

The response is a list of monographs, not a `results` object:

```json
[
  {
    "id": 8095,
    "title": "SERTRALINE - ORAL",
    "brand_names": "Zoloft"
  }
]
```

#### `GET /fdb/patient-education-monograph/{monograph_id}/`

Fetch one monograph, parsed into titled sections. An unknown `monograph_id` returns a 404 status.

```python
from canvas_sdk.utils.http import ontologies_http

response = ontologies_http.get_json("/fdb/patient-education-monograph/7061/")

if response.status_code == 200:
    monograph = response.json()
```

```json
{
  "id": 7061,
  "title": "METFORMIN - ORAL",
  "pronunciation": "(met-FOR-min)",
  "brand_names": "Glucophage",
  "disclaimer": "IMPORTANT: HOW TO USE THIS INFORMATION: ...",
  "sections": [
    {
      "heading": "USES",
      "paragraphs": [
        "Metformin is used with a proper diet and exercise program to control high blood sugar in people with type 2 diabetes."
      ]
    },
    {
      "heading": "STORAGE",
      "paragraphs": ["Store at room temperature away from light and moisture."]
    }
  ],
  "footer": [
    "Information last revised August 2026.",
    "Copyright(c) 2026 First Databank, Inc."
  ]
}
```

### Screening for drug–allergy interactions

**Used by:** the [Prescribe](/sdk/commands/#prescribe) safety screening; also callable directly from a plugin (it is not tied to a command field).

{% include alert.html type="info" content="Canvas runs this screening automatically on staged medication commands in the UI and displays the results to the provider. If you are using the SDK to automate the charting of these commands, that interactive screening may not surface — you may want to run this check yourself." %}

Canvas's drug–allergy screening — the same FDB-backed check the chart runs when a provider adds a medication — is available through `ontologies_http`.

`GET /fdb/medication-allergy/` takes a candidate medication and the patient's allergy list, both as JSON-encoded query parameters:

| Parameter              | Type        | Description                                                                                                                                        |
|------------------------|-------------|---------------------------------------------------------------------------------------------------------------------------------------------------|
| `consideredMedication` | JSON string | The candidate drug's FDB codings as a flat list of `[code, "FDB"]` pairs, e.g. `[["217012", "FDB"]]`.                                              |
| `allergyList`          | JSON string | The patient's allergies as `[code, category]` pairs, where `category` is the FDB allergen-concept type carried on the allergy record, e.g. `[["476", 1], ["1886", 6]]`. |

```python
import json
from urllib.parse import urlencode

from canvas_sdk.commands.constants import CodeSystems
from canvas_sdk.utils.http import ontologies_http
from canvas_sdk.v1.data import Medication, Patient


def fdb_codings(med: Medication) -> list[list[str]]:
    """The medication's FDB codings as [code, "FDB"] pairs."""
    return [
        [c.code, "FDB"]
        for c in med.codings.all()
        if c.code and c.system == CodeSystems.FDB
    ]


def screen_medication_against_allergies(patient: Patient, considered_med: Medication) -> list[dict]:
    # Candidate medication: [[code, "FDB"], ...]
    considered_codings = fdb_codings(considered_med)

    # Patient's allergies: [[fdb_allergen_code, category], ...]
    allergy_ids = []
    for allergy in patient.allergy_intolerances.committed():
        fdb_coding = next(
            (c for c in allergy.codings.all() if c.code and c.system == CodeSystems.FDB),
            None,
        )
        if fdb_coding:
            allergy_ids.append([fdb_coding.code, allergy.category])

    if not considered_codings or not allergy_ids:
        return []  # nothing to screen → "all clear"

    params = urlencode(
        {
            "consideredMedication": json.dumps(considered_codings),
            "allergyList": json.dumps(allergy_ids),
        }
    )
    return ontologies_http.get_json(f"/fdb/medication-allergy/?{params}").json()
```

The response is a list of interaction objects — one per matched allergy, distinguishing a direct match from a cross-sensitive one (e.g. a penicillin allergy against a cephalosporin). An `RXNORM` code can map to several FDB medications, and each one that matches an allergy gets its own object. An empty list `[]` means no interactions (all clear):

```json
[
  {
    "drug": { "...": "full FDB medication payload" },
    "allergy_concept": {
      "dam_allergen_concept_id": 476,
      "dam_allergen_concept_id_type": 1,
      "dam_allergen_concept_id_description": "Penicillins"
    },
    "specific_ingredients": [],
    "cross_sensitive_ingredients": []
  }
]
```

To screen a [routed medication](#get-fdbrouted-medication--search-dose-agnostic-medications), give it in `consideredMedication` as a `[med_routed_medication_id, "FDB_ROUTED_MED"]` pair, for example `[["3949", "FDB_ROUTED_MED"]]`. If the codings also include an `FDB` or `RXNORM` code, the check uses that code instead. In the response, `drug` then holds only the routed medication's id and description:

```json
"drug": {
  "med_routed_medication_id": 3949,
  "med_routed_medication_description": "warfarin oral"
}
```

### Screening for drug–drug interactions

**Used by:** the [Prescribe](/sdk/commands/#prescribe) safety screening; also callable directly from a plugin (it is not tied to a command field).

{% include alert.html type="info" content="Canvas runs this screening automatically on staged medication commands in the UI and displays the results to the provider. If you are using the SDK to automate the charting of these commands, that interactive screening may not surface — you may want to run this check yourself." %}

The sibling `GET /fdb/medication-list-interaction/` endpoint checks a single candidate medication against the patient's existing medication list. It checks the candidate against each existing med — it does **not** check the existing meds against each other. Both inputs are JSON-encoded query parameters:

| Parameter              | Type        | Description                                                                                                                        |
|------------------------|-------------|-----------------------------------------------------------------------------------------------------------------------------------|
| `consideredMedication` | JSON string | The candidate drug's FDB codings as a flat list of `[code, "FDB"]` pairs, e.g. `[["217012", "FDB"]]`.                              |
| `medicationList`       | JSON string | The patient's existing meds as a list of per-drug coding lists — **one inner list per drug**, e.g. `[[["155744", "FDB"]], [["261266", "FDB"]]]`. |

To screen a [routed medication](#get-fdbrouted-medication--search-dose-agnostic-medications) in either parameter, give it as a `[med_routed_medication_id, "FDB_ROUTED_MED"]` pair, for example `[["3949", "FDB_ROUTED_MED"]]`. If a drug's codings also include an `FDB` or `RXNORM` code, the check uses that code instead. In the response, `existing_medication` or `considered_medication` then holds the routed medication id, and `existing_medication_description` holds its description, such as `warfarin oral`.

> **Group `medicationList` one inner list per drug.** If you flatten it to one entry per coding row, a multi-coding drug can appear to interact with itself and produce false positives.

```python
import json
from urllib.parse import urlencode

from canvas_sdk.commands.constants import CodeSystems
from canvas_sdk.utils.http import ontologies_http
from canvas_sdk.v1.data import Medication, Patient


def fdb_codings(med: Medication) -> list[list[str]]:
    """The medication's FDB codings as [code, "FDB"] pairs."""
    return [
        [c.code, "FDB"]
        for c in med.codings.all()
        if c.code and c.system == CodeSystems.FDB
    ]


def screen_drug_drug(patient: Patient, considered_med: Medication) -> list[dict]:
    considered_medication = fdb_codings(considered_med)

    # One inner list per existing drug; exclude the candidate itself.
    medication_list = [
        fdb_codings(med)
        for med in Medication.objects.for_patient(patient).active()
        if med.id != considered_med.id
    ]
    medication_list = [codings for codings in medication_list if codings]

    if not considered_medication or not medication_list:
        return []

    params = urlencode(
        {
            "consideredMedication": json.dumps(considered_medication),
            "medicationList": json.dumps(medication_list),
        }
    )
    return ontologies_http.get_json(
        f"/fdb/medication-list-interaction/?{params}"
    ).json()
```

The response is a list of interaction objects, one per interacting pair:

```json
[
  {
    "existing_medication": 155744,
    "considered_medication": 217012,
    "existing_medication_description": "metformin 500 mg tablet",
    "severity": 2,
    "severity_text": "Severe Interaction: Action is required to reduce the risk of severe adverse interaction.",
    "monograph_text": ["Drug A / Drug B", "Clinical Effects: ...", "..."]
  }
]
```

`severity` uses FDB's DDIM scale — **lower number = more clinically significant** (the chart uses the same scale):

| `severity` | Meaning                                        |
|------------|------------------------------------------------|
| `1`        | Contraindicated drug combination               |
| `2`        | Severe interaction                             |
| `3`        | Moderate interaction                           |
| `9`        | Undetermined severity / alternative therapy    |

**Screening several new medications at once:** checking each new med only against the patient's *current* list misses interactions *between* the new meds. Accumulate — after screening each new med, add it to the list you screen the next one against:

```python
from canvas_sdk.v1.data import Medication, Patient

patient = Patient.objects.get(id="e5f6a7b8-9c0d-4e1f-8a2b-3c4d5e6f7a8b")
new_meds = list(Medication.objects.none())  # the medications you're about to add

existing = list(Medication.objects.for_patient(patient).active())
for new_med in new_meds:
    # screen new_med against `existing`, then:
    existing.append(new_med)  # so the next new med is checked against it too
```

## Making requests to the Pharmacy service

Plugin authors can make requests to our Pharmacy service using the `PharmacyHttp` client. 
This client provides a simplified interface for searching pharmacies and retrieving pharmacy details.

```python
from canvas_sdk.utils.http import pharmacy_http
```

Unlike the general Http client, PharmacyHttp only provides two specific methods for pharmacy operations. 
Direct HTTP methods (get, post, put, patch) are not available.

### Searching for pharmacies

Search for pharmacies using full-text search, specific field filters, or location-based ordering.

**Parameters**:

| Name                | Type      | Required | Description                                                       |
| :------------------ | :-------- | :------- | :---------------------------------------------------------------- |
| `search_term`       | _string_  | `false`  | Full-text search across name, address, city, state, zip, and NCPDP ID. |
| `latitude`          | _string_  | `false`  | Latitude coordinate for location-based ordering.                  |
| `longitude`         | _string_  | `false`  | Longitude coordinate for location-based ordering.                 |
| `id`                | _integer_ | `false`  | Exact pharmacy ID match.                                          |
| `ncpdp_id`          | _string_  | `false`  | Exact NCPDP ID match.                                             |
| `organization_name` | _string_  | `false`  | Case-insensitive contains match on organization name.             |
| `specialty_type`    | _string_  | `false`  | Case-insensitive contains match on specialty type (e.g. "Retail"). |
| `state`             | _string_  | `false`  | Case-insensitive exact match on state (e.g. "NY").                |
| `zip_code_prefix`   | _string_  | `false`  | One or more comma-separated zip code prefixes (e.g. "100,902").   |

**Example**:

```python
from canvas_sdk.utils.http import pharmacy_http

# Full-text search by name
results = pharmacy_http.search_pharmacies("CVS")

# Search with location-based ordering
results = pharmacy_http.search_pharmacies(
    "pharmacy",
    latitude="40.7128",
    longitude="-74.0060"
)

# Filter by state and specialty type
results = pharmacy_http.search_pharmacies(state="NY", specialty_type="Retail")

# Filter by zip code prefixes
results = pharmacy_http.search_pharmacies(zip_code_prefix="100,902")

# Look up by exact NCPDP ID
results = pharmacy_http.search_pharmacies(ncpdp_id="1234567")

# The results list contains pharmacy objects like:
# [
#   {
#     "id": 123456,
#     "distance_miles": 0.8,
#     "ncpdp_id": "1234567",
#     "store_number": "#1234",
#     "organization_name": "CVS Pharmacy #1234",
#     "address_line_1": "123 MAIN ST",
#     "address_line_2": "",
#     "city": "New York",
#     "state": "NY",
#     "zip_code": "10001",
#     "phone_primary": "2125551234",
#     "fax": "2125555678",
#     "latitude": 40.7128,
#     "longitude": -74.0060,
#     "npi": "1234567890",
#     "specialty_type": "Retail",
#     ...
#   },
#   ...
# ]
```

### Looking up a pharmacy by NCPDP ID

Retrieve detailed information about a specific pharmacy using its NCPDP (National Council for Prescription Drug Programs) identifier.

**Parameters**:

| Name        | Type     | Required | Description                          |
| :---------- | :------- | :------- | :----------------------------------- |
| `ncpdp_id`  | _string_ | `true`   | The NCPDP identifier of the pharmacy.|

**Example**:

```python
from canvas_sdk.utils.http import pharmacy_http

# Look up a specific pharmacy
pharmacy = pharmacy_http.get_pharmacy_by_ncpdp_id("1234567")

# The response contains detailed pharmacy information:
# {
#   "id": 123456,
#   "ncpdp_id": "1234567",
#   "store_number": "#1234",
#   "organization_name": "Example Pharmacy #1234",
#   "address_line_1": "123 MAIN ST",
#   "address_line_2": "",
#   "city": "New York",
#   "state": "NY",
#   "zip_code": "10001",
#   "country": "US",
#   "standardized_address_line_1": "123 Main St",
#   "standardized_city": "New York",
#   "standardized_state": "NY",
#   "standardized_zip_code": "100010000",
#   "phone_primary": "2125551234",
#   "fax": "2125555678",
#   "email": "",
#   "active_start_time": "2020-01-01T00:00:00Z",
#   "active_end_time": "2099-12-31T23:59:59Z",
#   "service_level": "New~Refill~Change~Cancel~ControlledSubstance",
#   "npi": "1234567890",
#   "specialty_type": "Retail",
#   "dea_number": "",
#   "organization_type": "Pharmacy",
#   "organization_id": 1234567,
#   "latitude": 40.7128,
#   "longitude": -74.0060,
#   ...
# }
```

### Response fields

Both methods return pharmacy objects with the following key fields:

- `ncpdp_id`: Unique NCPDP identifier for the pharmacy
- `organization_name`: Name of the pharmacy
- `address_line_1`, `address_line_2`, `city`, `state`, `zip_code`: Physical address
- `phone_primary`: Primary phone number
- `fax`: Fax number
- `npi`: National Provider Identifier
- `specialty_type`: Type of pharmacy (e.g., "Retail", "Mail Order")
- `service_level`: Services available (e.g., "New~Refill~Change~Cancel~ControlledSubstance")
- `latitude`, `longitude`: Geographic coordinates
- `distance_miles`: Distance from search location (only present in search results when location is provided)

## Making requests to the Science service

Plugin authors can make requests to our Science service using the
`science_http` wrapper. The Science service backs autocomplete behavior in
the Canvas note UI for imaging order codes (via parse templates) and for
imaging centers and other clinical contacts.

```python
from canvas_sdk.utils.http import science_http
```

Like `ontologies_http` and `pharmacy_http`, `science_http` is a JSON-only
client. You can call `get_json()` and access the response with `json()` and
`status_code`. Direct `get`/`post`/`put`/`patch` methods are not available.

### Searching for imaging codes

Use this to populate the `image_code` field of [`ImagingOrderCommand`](/sdk/commands/#imagingorder). `GET /parse-templates/imaging-reports/` accepts these query parameters:

| Parameter | Type   | Description                                       |
|-----------|--------|---------------------------------------------------|
| `query`   | string | Full-text search over imaging report templates.   |
| `format`  | string | Response format; pass `json`.                     |
| `limit`   | int    | Maximum number of results to return.              |

```python
from urllib.parse import urlencode
from canvas_sdk.utils.http import science_http

params = {"query": "chest x-ray", "format": "json", "limit": 10}
response_json = science_http.get_json(f"/parse-templates/imaging-reports/?{urlencode(params)}").json()
```

The response contains a `results` list of imaging report templates:

```json
{
  "results": [
    {
      "code": "71046",
      "name": "X-ray of chest, 2 views",
      "code_system": "CPT"
    }
  ]
}
```

Use the returned `code` on the command:

```python
from urllib.parse import urlencode

from canvas_sdk.commands import ImagingOrderCommand
from canvas_sdk.utils.http import science_http

params = {"query": "chest x-ray", "format": "json", "limit": 10}
response_json = science_http.get_json(f"/parse-templates/imaging-reports/?{urlencode(params)}").json()

command = ImagingOrderCommand(
    note_uuid="8f4b1e2c-9a3d-4c7e-b1f6-2d5a8c0e3b47",
    image_code=response_json["results"][0]["code"],
    diagnosis_codes=["R05"],
)
```

### Searching for contacts and service providers

`GET /contacts/` searches the external contact directory — referring providers, specialists, imaging centers, and other service providers. Use it to populate a `ServiceProvider` on commands such as [Refer](/sdk/commands/#refer) and [Imaging Order](/sdk/commands/#imagingorder), to add external care-team members, or to look up a fax number for outbound faxing. Imaging centers are just contacts with a radiology job title — filter for them with `job_title__icontains=radiology`.

Query parameters (all optional; combine as needed):

| Parameter                                          | Type   | Description                                                                                     |
|----------------------------------------------------|--------|-------------------------------------------------------------------------------------------------|
| `search` (or `query`)                              | string | Full-text search over first/last name, practice name, job title, business address, phone, and fax. |
| `job_title__icontains`                             | string | Filter by job-title substring — pass `radiology` to limit results to imaging centers.           |
| `business_postal_code__in`                         | string | Comma-separated ZIP codes. A contact matches when its business ZIP code is in the list.         |
| `business_state__in`                               | string | Comma-separated two-letter state codes, such as `CA,TX`. A contact matches when its business state is in the list, whether the contact stores the code or the full state name. Case and surrounding spaces are ignored. |
| `first_name__icontains`, `last_name__icontains`    | string | Filter by contact name.                                                                         |
| `practice_name__icontains`                         | string | Filter by practice name.                                                                        |
| `business_fax__icontains`, `business_fax`          | string | Filter by fax number (substring, or exact match).                                               |
| `format`                                           | string | Response format; pass `json`.                                                                   |

When you pass both `business_postal_code__in` and `business_state__in`, a contact matches if its ZIP code or its state is in the lists. The other filters and `search` still apply to those matches.

```python
from urllib.parse import urlencode
from canvas_sdk.utils.http import science_http

# General service-provider search (e.g. for a referral)
params = {"search": "cardiology", "format": "json"}
response_json = science_http.get_json(f"/contacts/?{urlencode(params)}").json()

# Imaging centers: narrow to a radiology job title
params = {
    "search": "advanced imaging",
    "job_title__icontains": "radiology",
    "format": "json",
    # Optional location filters (a contact matches either one):
    # "business_postal_code__in": "10001,10002",
    # "business_state__in": "NY,NJ",
}
response_json = science_http.get_json(f"/contacts/?{urlencode(params)}").json()
```

The response contains a `results` list of contact objects:

```json
{
  "results": [
    {
      "firstName": "...",
      "lastName": "...",
      "practiceName": "Advanced Imaging Center",
      "specialty": "Radiology",
      "businessPhone": "2125551234",
      "businessFax": "2125555678",
      "businessAddress": "123 Main St, New York, NY 10001",
      "notes": "..."
    }
  ]
}
```

Pass a selected contact as the `service_provider` on [Refer](/sdk/commands/#refer), [Imaging Order](/sdk/commands/#imagingorder), or other commands that accept a `ServiceProvider`; its `businessFax` and `businessAddress` also drive outbound faxing.

## Getting a patient portal login link

Plugin authors can mint a patient's portal login link using `patient_portal_http`, then deliver portal invites and password resets over their own transport (their own SMS or email provider) instead of letting Canvas send them. To have Canvas send the invite for you instead, use [Send Invite](/sdk/patient-portal/#send-invite).

```python?partial=true
from canvas_sdk.utils.patient_portal import PatientPortalLinkError, patient_portal_http
```

Unlike the other service clients, `patient_portal_http` is imported from its own `canvas_sdk.utils.patient_portal` module, and it exposes only `get_login_url`.

### get_login_url

Mints a login link for a patient and returns it as a string.

**Parameters**:

| Name         | Type      | Required | Description                                                                                                                                                                              |
| :----------- | :-------- | :------- | :--------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `patient_id` | _string_  | `true`   | The `id` of the [Patient](/sdk/data-patient/#patient).                                                                                                                                                      |
| `link_type`  | `"invite"` or `"reset"` | `false`  | Defaults to `"invite"`. Both return the same link: when it is opened, the portal shows account activation or password reset based on whether the patient has already registered. Read `is_portal_registered` on the [CanvasUser](/sdk/data-canvasuser) data module to choose the copy of the message you send. |
| `next_path`  | _string_  | `false`  | Where in the portal to land the patient, up to 50 characters. Defaults to `"/"`. A path that leaves the portal is rejected. See [`next_path` destinations](#next_path-destinations).                                                                             |
| `ttl`        | _integer_ | `false`  | The link's lifetime, in seconds, from `1` to `86400` (24 hours). A value outside that range raises `PatientPortalLinkError`. Omit it to use the instance's own default, described below. |

#### `next_path` destinations

| Path | Lands the patient on |
| :--- | :------------------- |
| `/` | The portal landing page. |
| `/appointments` | Appointments, including self-scheduling. |
| `/messaging` | Messages. |
| `/payments` | Payments. |
| `/labs` | Lab results. |
| `/records` | Health records. |
| `/my-health` | My Health. |
| `/contact` | Contact. |
| `/application/<application_id>` | A patient [application](/sdk/handlers-applications/) your plugin ships. See below for the id. |

The landing page and applications are always reachable. Every other destination requires that section to be turned on for the instance, and a path whose section is off sends the patient to the portal's login screen instead.

`<application_id>` is the base64 of the application's `identifier`, which the [Application](/sdk/data-application/) data module holds:

```python?partial=true
from base64 import b64encode

from canvas_sdk.v1.data import Application

application = Application.objects.get(name="Care Plan")
application_id = b64encode(application.identifier.encode()).decode()
next_path = f"/application/{application_id}"
```

An identifier defaults to `<module>:<ClassName>`, and base64 makes it about a third longer again, so this fits the 50-character limit only for identifiers of 27 characters or fewer. Give an application you intend to link to a short module path, and check the length of the path you build before relying on it.

Omitting `ttl` uses the `normal` tier of the instance's access token expiration setting, which Canvas ships as `10800` (3 hours). An instance can hold a different value, so treat 3 hours as the shipped default rather than a guarantee. The `86400` cap is the longest tier that setting ships with.

**Returns**: the login URL as a string.

`get_login_url()` raises `PatientPortalLinkError` when it can't obtain a link: Canvas was unreachable, returned a non-success response, or returned a response with no link. This is the one exception to catch, because a plugin can't catch the underlying `requests` exceptions.

{% include alert.html type="warning" content="Treat the link as a credential: it authenticates as the patient and authorizes a password change. Deliver it only over a channel you have verified for the patient, and never log it." %}

The following handler fires when a patient's mobile number is added or changed, mints a link for the patient on the event, chooses the message copy from whether they have registered, and texts it over the plugin's own provider.

**Example**:

```python?partial=true
from canvas_sdk.effects import Effect
from canvas_sdk.events import EventType
from canvas_sdk.handlers import BaseHandler
from canvas_sdk.utils import Http
from canvas_sdk.utils.patient_portal import PatientPortalLinkError, patient_portal_http
from canvas_sdk.v1.data import PatientContactPoint
from canvas_sdk.v1.data.common import ContactPointSystem, ContactPointUse


class InvitePatient(BaseHandler):
    # A number can arrive as a new contact point or as an edit to an existing one.
    RESPONDS_TO = [
        EventType.Name(EventType.PATIENT_CONTACT_POINT_CREATED),
        EventType.Name(EventType.PATIENT_CONTACT_POINT_UPDATED),
    ]

    def compute(self) -> list[Effect]:
        # The event targets the contact point, which carries the patient it belongs to.
        contact_point = PatientContactPoint.objects.get(id=self.target)

        # Only the mobile number, since this handler sends a text.
        if (
            contact_point.system != ContactPointSystem.PHONE
            or contact_point.use != ContactPointUse.MOBILE
        ):
            return []

        # The link is a credential, so only send it to a number the patient confirmed.
        if not contact_point.last_verified:
            return []

        patient = contact_point.patient
        user = patient.user
        if user is None:
            return []  # No portal user yet, so nothing to invite.

        # A registered patient gets a password reset; a new one gets an activation
        # invite. The portal decides the same way when the link is opened.
        registered = user.is_portal_registered
        link_type = "reset" if registered else "invite"

        try:
            login_url = patient_portal_http.get_login_url(patient.id, link_type=link_type)
        except PatientPortalLinkError:
            return []

        body = (
            f"Reset your Canvas portal password: {login_url}"
            if registered
            else f"Activate your Canvas portal account: {login_url}"
        )

        # Deliver over your own verified channel: here, an SMS provider's API.
        Http().post(
            "https://sms-provider.example.com/send",
            headers={"Authorization": "Bearer <your-provider-token>"},
            json={"to": contact_point.value, "body": body},
        )

        return []
```

For a full, runnable plugin that mints a link, delivers it over a configurable provider, and reports the provider's delivery status, see the [patient_portal_link example plugin](https://github.com/canvas-medical/canvas-plugins/tree/main/example-plugins/patient_portal_link).

## Searching for open appointment slots

A plugin with its own booking screen can offer the same open appointment times as the native Canvas booking screens by calling `appointment_slots_http.search_slots()`. Canvas runs its own slot search: it expands recurring availability and its exceptions, subtracts booked appointments and holds, and applies the visit type. Your plugin doesn't rebuild that calculation from [Calendar](/sdk/data-calendar/) and [Appointment](/sdk/data-appointment/) records, and later fixes to the native search apply to your screen too.

To change the slots the native scheduler offers patients instead of building your own screen, see [Shape Self-Scheduling](/sdk/patient-portal/#shape-self-scheduling).

```python?partial=true
from canvas_sdk.utils.appointment_slots import Slot, SlotSearchError, appointment_slots_http
```

Like `patient_portal_http`, `appointment_slots_http` is imported from its own module, and it exposes only `search_slots`.

### search_slots

Searches for open appointment times and returns them as a list of `Slot` objects. Each call runs a new search.

**Parameters**:

| Name                     | Type                  | Required | Description |
| :----------------------- | :-------------------- | :------- | :---------- |
| `location_id`            | _string_              | `true`   | The `id` of the [PracticeLocation](/sdk/data-practicelocation/). |
| `start`                  | _datetime_            | `true`   | The start of the search, with a time zone. Canvas returns only the slots that start at or after it. To require a minimum notice, add it here, for example `now + timedelta(hours=24)`. |
| `end`                    | _datetime_            | `true`   | The end of the search, with a time zone. It must be after `start` and at most 31 days after it. |
| `duration`               | _integer_             | `true`   | The visit length in minutes, from `1` to `1440`. |
| `staff_ids`              | _list of strings_     | `false`  | The `id` of each [Staff](/sdk/data-staff/) member to search. Each must be a schedulable provider. Omit it to search every schedulable provider. |
| `visit_type_id`          | _string_              | `false`  | The `id` of the visit type's [NoteType](/sdk/data-note/#notetype). Availability limited to other visit types is left out. |
| `exclude_appointment_id` | _string_              | `false`  | The `id` of an [Appointment](/sdk/data-appointment/) being rescheduled. Its own time is returned as open. |
| `grid_minutes`           | _integer_             | `false`  | The spacing of slot start times, from `1` to `60`. Defaults to `15`. Canvas also offers back-to-back starts from the beginning of each open period, so some starts fall between grid stops, such as one right after a booking ends. |
| `respect_holds`          | _boolean_             | `false`  | Whether to apply the same-day and next-day holds on provider calendars. Defaults to `True`. |

**Returns**: a list of `Slot` objects, each an open time with one provider. A `Slot` can't be changed after it's created.

| Attribute  | Type       | Description |
| :--------- | :--------- | :---------- |
| `staff_id` | _string_   | The `id` of the [Staff](/sdk/data-staff/) member the slot is with. |
| `start`    | _datetime_ | When the appointment would start, in the instance's time zone. |
| `end`      | _datetime_ | When the appointment would end, in the instance's time zone. |

A slot isn't a hold, and another booking can take it after you search. Search again just before you book.

**Errors**:

- `ValueError`: `start` or `end` has no time zone. Pass a time-zone-aware datetime, such as `datetime.now(timezone.utc)`.
- `SlotSearchError`: the search didn't complete. Catch this exception rather than the underlying `requests` exceptions, which a plugin can't catch. Its `status_code` and `message` attributes describe the cause:
  - `400`: a parameter names a record Canvas doesn't have, or a value is outside the ranges above. The message names the parameter.
  - `503`: Canvas couldn't read the provider calendars. Try the search again later.
  - `0`: the plugin couldn't reach Canvas.

**Example**:

The following SimpleAPI route returns the 30-minute slots a logged-in patient can book at a location over the next week, starting 24 hours from now.

```python
from datetime import datetime, timedelta, timezone
from http import HTTPStatus

from canvas_sdk.effects import Effect
from canvas_sdk.effects.simple_api import JSONResponse, Response
from canvas_sdk.handlers.simple_api import PatientSessionAuthMixin, SimpleAPIRoute
from canvas_sdk.utils.appointment_slots import SlotSearchError, appointment_slots_http
from canvas_sdk.v1.data import Staff


class OpenSlots(PatientSessionAuthMixin, SimpleAPIRoute):
    PATH = "/slots"

    def get(self) -> list[Response | Effect]:
        location_id = self.request.query_params["location_id"]

        # Patients must book at least 24 hours ahead.
        start = datetime.now(timezone.utc) + timedelta(hours=24)

        try:
            slots = appointment_slots_http.search_slots(
                location_id=location_id,
                start=start,
                end=start + timedelta(days=7),
                duration=30,
            )
        except SlotSearchError as error:
            # A 400 means the request itself needs fixing; anything else is worth retrying.
            status = (
                HTTPStatus.BAD_REQUEST
                if error.status_code == 400
                else HTTPStatus.SERVICE_UNAVAILABLE
            )
            return [JSONResponse({"error": error.message}, status_code=status)]

        # Look up every provider's name in one query, rather than once per slot.
        staff_names = {
            staff["id"]: f"{staff['first_name']} {staff['last_name']}"
            for staff in Staff.objects.filter(
                id__in={slot.staff_id for slot in slots}
            ).values("id", "first_name", "last_name")
        }

        return [
            JSONResponse(
                {
                    "slots": [
                        {
                            "staff_id": slot.staff_id,
                            "staff_name": staff_names.get(slot.staff_id),
                            "start": slot.start.isoformat(),
                            "end": slot.end.isoformat(),
                        }
                        for slot in slots
                    ]
                }
            )
        ]
```

<br/>
<br/>
<br/>
