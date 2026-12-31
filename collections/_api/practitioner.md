---
title: Practitioner
sections:
  - type: section
    blocks:
      - type: apidoc
        name: Practitioner
        article: "a"
        description: >-
         A person who is directly or indirectly involved in the provisioning of healthcare.<br><br>
         [https://hl7.org/fhir/us/core/STU6.1/StructureDefinition-us-core-practitioner.html](https://hl7.org/fhir/us/core/STU6.1/StructureDefinition-us-core-practitioner.html)<br><br>
          To create a new staff member manually in the Canvas UI, see this [article](https://canvas-medical.help.usepylon.com/articles/4283873790-add-a-new-staff-member).<br><br>
          
        # source: discussion #1708
        additional_information: |-
          - Search returns only schedulable practitioners unless `include-non-schedulable-practitioners` is `true`. A practitioner is schedulable when at least one of their roles is in the organization's `SCHEDULABLE_STAFF_ROLES` setting; a practitioner with no such role (for example, a Medical Assistant) is left out of search results regardless of `active` or any other parameter.
        attributes:
          - name: id
            type: string
            required_in: update
            description: >-
              Unique Canvas identifier for this resource. It's the same value as the `id` of the staff member in the SDK [`Staff`](/sdk/data-staff/#staff) data model: a 32-character dashless UUID, such as `4150cd20de8a470aa570a852859ac87e`. To read the FHIR resource for a `Staff` record from your plugin, request `Practitioner/<Staff.id>`.<br><br>
              To find a staff member's id in Settings, open the Staff list. The id is in the **Key** column, and in the **Key** field on the staff member's page. Use it exactly as shown, without hyphens.<br><br>
              If `GET Practitioner/<id>` returns the staff member but a search leaves them out, they probably aren't schedulable. Search includes non-schedulable practitioners only when you pass `include-non-schedulable-practitioners=true`, as **Additional information** above describes.
          - name: extension
            type: array[json]
            description: Canvas supports specific FHIR extensions on this resource. 
            create_description: Canvas supports specific FHIR extensions on this resource. In order to identify which extension maps to specific fields in Canvas, the url field is used as an exact string match.
            update_description: Canvas supports specific FHIR extensions on this resource. In order to identify which extension maps to specific fields in Canvas, the url field is used as an exact string match.<br><br> 
              During updates, When an extension is omitted from the payload request, it will be considered as an intention to remove the value stored associated to that field, thus their values will be deleted in Canvas. The only exception is the username extension, which remains unchanged and this API will return error if the update request is trying to change the Practitioner’s (Staff) username.
            attributes:
              - name: url
                type: string
                required_in: create, update
                description: Identifies the meaning of the extension
                enum_options:
                  - value: http://schemas.canvasmedical.com/fhir/extensions/practitioner-user-username
                  - value: http://schemas.canvasmedical.com/fhir/extensions/practitioner-personal-meeting-room-link
                  - value: http://schemas.canvasmedical.com/fhir/extensions/practitioner-primary-practice-location
                  - value: http://schemas.canvasmedical.com/fhir/extensions/practitioner-signature
                  - value: http://schemas.canvasmedical.com/fhir/extensions/roles
              - name: valueString
                type: string
                description_for_all_endpoints: Value of extension.<br><br> The `valueString` attribute is needed for the username extension where the `url` is `http://schemas.canvasmedical.com/fhir/extensions/practitioner-user-username`. <br><br> A username is a unique and often personalized identifier that an individual or entity uses to access a computer system, online platform, or any other service that requires user authentication.
                create_description: >-
                  The username is optional. If you omit the username extension, Canvas generates a username from the practitioner's given and family names in lowercase, such as `janedoe` for Jane Doe. The request fails if another staff member already has the username you send or the one Canvas generates, so send a unique username when two practitioners share a name. A username is up to 150 characters of letters, digits, and `@`, `.`, `+`, `-`, or `_`.
                update_description: >-
                  You can't change a practitioner's username. If you send the username extension, its `valueString` must match the practitioner's current username, or the update fails with a 422 error. If you omit the username extension, the username stays the same.
              - name: valueUrl
                type: string
                description: Value of extension.<br><br> The `valueUrl` attribute is needed for the meeting link extension where the `url` is `http://schemas.canvasmedical.com/fhir/extensions/practitioner-personal-meeting-room-link`. This value will represent the url that will be associated to any telehealth notes in Canvas. 
              - name: valueReference
                type: json
                description: Value of extension.<br><br> The `valueReference` attribute is needed for the primary location extension where the `url` is `http://schemas.canvasmedical.com/fhir/extensions/practitioner-primary-practice-location`. This attribute will be the reference the practitioner's primary location they practice at. 
                attributes:
                  - name: reference
                    type: string
                    required_in: create
                    description: The reference string of the location in the format of `"Location/95b9ac2d-e963-4d7a-b165-7901870f1663"`.
                  - name: type
                    type: string
                    description: Type the reference refers to (e.g. "Location").
              - name: valueAttachment
                type: json
                description: >- 
                    Value of extension.<br><br> The `valueAttachment` attribute is needed for the signature extension where the `url` is `http://schemas.canvasmedical.com/fhir/extensions/practitioner-signature`. This attribute represents the attachment of the practitioner’s real handwritten signature file.
                create_and_update_description: >-
                    Value of extension.<br><br> The `valueAttachment` attribute is needed for the signature extension where the `url` is `http://schemas.canvasmedical.com/fhir/extensions/practitioner-signature`. This attribute represents the attachment of the practitioner’s real handwritten signature file.
                attributes:
                  - name: data
                    type: string
                    description: A base64-encoded file. 
                    required_in: create
                    exclude_in: search, read
                  - name: extension
                    description: Extension for backward-compatible URLs 
                    type: json
                    exclude_in: create, update
                  - name: url
                    type: string
                    description: URI where the data can be found. This URL requires a Bearer token and returns a redirect to a pre-signed S3 URL. See <a href="/api/accessing-resource-attachment-files">Accessing Resource Attachment Files</a> for details on how to access the file.
                    exclude_in: create, update
              - name: extension
                type: array[json]
                description: For the Role extensions where the url is `http://schemas.canvasmedical.com/fhir/extensions/roles`, the `extension` attribute is used to define the list of role's this practitioner has at the practice. 
                attributes: 
                  - name: url
                    type: string
                    description: Identifies the meaning of the extension.
                    enum_options: 
                      - value: code
                  - name: valueCoding
                    type: json
                    required_in: create, update
                    attributes: 
                      - name: system
                        description: The system url of the coding.
                        type: string
                        required_in: create, update
                        enum_options: 
                          - value: http://schemas.canvasmedical.com/fhir/roles
                      - name: code
                        required_in: create, update
                        description: The internal code. Examples of expected values include RN, CA, MA, etc. Some of these values are built in to each Canvas instance but are customizable. Each code must match a role defined in your Canvas instance; the request fails if any code doesn't. See this [article](https://canvas-medical.help.usepylon.com/articles/6649603926-staff-roles) for more information.
                        type: string
                      - name: display
                        description: The display name of the coding.
                        type: string
          - name: identifier
            type: array[json]
            description: A secondary identifier for the Practitioner. This is the NPI number of the Practitioner in Canvas.
            create_description: >-
              The practitioner's NPI number. The NPI is optional, so you can create a practitioner without an `identifier`. To store an NPI, send one identifier with both `system` and `value`.
            update_description: >-
              The practitioner's NPI number. The NPI is optional, so you can send an update without an `identifier`. To store an NPI, send one identifier with both `system` and `value`.<br><br>
              If you omit `identifier` during an update, Canvas removes the practitioner's stored NPI. To keep the NPI, send it in every update.
            attributes:
              - name: system
                type: string
                description: The `system` attribute specifies the namespace in which the identifier value is unique. 
                create_and_update_description: Set to `http://hl7.org/fhir/sid/us-npi`. Required when you send an `identifier`.
                enum_options:
                  - value: http://hl7.org/fhir/sid/us-npi
              - name: value
                type: string
                description: Practitioner's NPI number. Its value must be a 10 digit number.
                create_and_update_description: The practitioner's 10-digit NPI number. Required when you send an `identifier`. A value longer than 10 characters fails.
          - name: active
            type: boolean
            description: A boolean to specify if the practitioner is active in the healthcare system. If this value is not set, Canvas will default this to true.
          - name: name
            type: array[json]
            required_in: create, update
            description: The name associated with the practitioner.
            attributes:
              - name: use
                type: enum [ usual ]
                description: The 'use' attribute specifies the context in which the name is used. For this API, the only permitted value is 'usual,' which indicates that the name provided is the name typically used to identify the practitioner in daily practice.
                required_in: create, update
              - name: text
                type: string
                description: Text representation of the full name.
                exclude_in: create, update
              - name: family
                type: string
                description: Practitioner's last name.
                required_in: create, update
              - name: given
                type: array[string]
                required_in: create, update
                description: Practitioner's first name. Only one first name is allowed.
              - name: prefix
                type: array[string]
                description: Parts that come before the name.
                exclude_in: create, update
              - name: suffix
                type: array[string]
                description: Parts that come after the name.
                exclude_in: create, update
          - name: telecom
            type: array[json]
            required_in: create, update
            description: Practitioner contact point(s) (email / phone / fax).
            create_description: >-
              Practitioner contact point(s) (email / phone / fax).
              <br><br>
              At least one contact point with the specifications `system`: **phone** and `use`: **work** is required and it is designated as the primary phone for the Practitioner.
              <br><br>
              There must be exactly one contact point with the specifications `system`: **email** and `rank`: **1**. An error will be triggered if there is more than one `email` with `rank` set to **1**, however, multiple emails with other ranks (e.g., rank 2, 3, 4, etc.) are allowed.
            update_description: >-
              Practitioner contact point(s) (email / phone / fax).
              <br><br>
              At least one contact point with the specifications `system`: **phone** and `use`: **work** is required as the primary phone for the Practitioner.
              <br><br>
              There must be exactly one contact point with the specifications `system`: **email** and `rank`: **1**. An error will be triggered if there is more than one `email` with `rank` set to **1**, however, multiple emails with other ranks (e.g., rank 2, 3, 4, etc.) are allowed.
              <br><br>
              **IMPORTANT**: The rank **1** email is the practitioner's login email, where password reset links are sent, so an update can't set it to a new address: the rank **1** email must be one the practitioner already has. To add an email, give it a rank of **2** or higher and omit `id`. An email contact point that includes an `id` must keep its current value. A request that breaks either rule fails with the error `Updating email telecoms (email Contact Points) is not allowed at this moment. Emails must remain the same.`
            attributes:
              - name: id
                type: string
                description: The identifier (ID) of the telecom (contact point) record in Canvas.
                exclude_in: create
                update_description:
                  The identifier (ID) of the telecom (contact point) record in Canvas. <br><br>
                  If you want to update a specific telecom record in Canvas, use this property to target that record. <br><br>
                  If you omit "id" during update, a new telecom record will be created.
              - name: system
                type: enum [ phone | fax | email | pager | other ]
                required_in: create, update
                description: Telecommunications form for contact point - what communications system is required to make use of the contact.
              - name: value
                type: string
                required_in: create, update
                description: The actual contact point details, in a form that is meaningful to the designated communication system (i.e. phone number or email address).
                create_and_update_description:
                  The actual contact point details, in a form that is meaningful to the designated communication system (i.e. phone number or email address).
                  Values for phone numbers (where "system" is set to "phone") must be only digits, with no sign characters or spaces.
              - name: use
                type: enum [ home | work | temp | old | mobile ]
                required_in: create, update
                description: Identifies the purpose for the contact point.
              - name: rank
                type: integer
                required_in: create, update
                description: Specifies a preferred order in which to use a set of contacts. ContactPoints with lower rank values are more preferred than those with higher rank values.
          - name: address
            type: array[json]
            description: Address(es) of the practitioner entered in Canvas. No default values will be set.
            attributes:
              - name: id
                type: string
                description: The identifier (ID) of the address record in Canvas.
                exclude_in: create
                update_description:
                  The identifier (ID) of the address record in Canvas. <br><br>
                  If you want to update a specific address record in Canvas, use this property to target that record. <br><br>
                  If you omit "id" during update, a new address record will be created.
              - name: use
                type: enum [ home | work | temp | old | billing ]
                required_in: create, update
                description: Defines the purpose of this address.
              - name: type
                type: enum [ both | physical | postal ] 
                required_in: create, update
                description: Distinguishes between physical addresses (those you can visit) and mailing addresses (e.g. PO Boxes and care-of addresses). Most addresses are both.
              - name: line
                type: array[string]
                description: This component contains the house number, apartment number, street name, street direction, P.O. Box number, delivery hints, and similar address information.<br><br> The first item in the list will be address line 1 in Canvas. The rest of the items in the list will be concatenated to be address line 2.
              - name: city
                type: string
                description: The name of the city, town, suburb, village or other community or delivery center.
              - name: state
                type: string
                description: Two-letter state abbreviation of the address.
              - name: postalCode
                type: string
                description: The 5-digit postal code of the address.
              - name: country
                type: string
                description: Specifies the country in which the practitioner's address is located. This field typically contains the name of the country, following the ISO 3166 standard.
          - name: birthDate
            type: date
            required_in: create, update
            description: The date on which the practitioner was born, formatted as YYYY-MM-DD.
          - name: photo
            type: array[json]
            description: Practitioner photo(s).
            attributes:
              - name: url
                type: string
                required_in: create, update
                description: Uri where the data can be found.
              - name: title
                type: string
                description: Label to display in place of the data.
          - name: qualification
            type: array[json]
            description: Practitioner license(s)
            attributes:
              - name: identifier
                type: array[json]
                required_in: create, update
                description: This component identifies the issuing authority of the Practitioner's qualification (license).
                attributes:
                  - name: system
                    type: string
                    required_in: create, update
                    description: The `system` attribute specifies the namespace in which the identifier value is unique. 
                    create_and_update_description: Set to `http://schemas.canvasmedical.com/fhir/extensions/issuing-authority-url`.
                    enum_options:
                      - value: http://schemas.canvasmedical.com/fhir/extensions/issuing-authority-url
                  - name: value
                    type: string
                    required_in: create, update
                    description: The `value` attribute contains the actual identifier assigned to the practitioner's qualification. This value is unique within the context defined by the `system` attribute. It can be any string that serves as a meaningful identifier, such as a license number, certification ID, or other relevant qualification identifiers.
              - name: code
                type: json
                description: License type coding object. Specifies the type of license that practitioner holds.
                attributes:
                  - name: text
                    type: string
                    description: The license type code. This field specifies the type of license that practitioner holds.
                    enum_options:
                      - value: CLIA
                      - value: DEA
                      - value: PTAN
                      - value: SPI
                      - value: STATE
                      - value: TAXONOMY
                      - value: OTHER
              - name: period
                type: json
                required_in: create, update
                description: A component of the Practitioner's license that defines validity period of the license with starting and the ending dates.
                attributes:
                  - name: start
                    type: string
                    required_in: create, update
                    description: Start date of the Practitioner's license. Expected date format is YYYY-MM-DD (Example - "2020-01-01")
                  - name: end
                    type: string
                    required_in: create, update
                    description: End date of the Practitioner's license. Expected date format is YYYY-MM-DD (Example - "2020-01-01")
              - name: issuer
                type: json
                required_in: create, update
                description: The authority that issued the Practitioner's license.
                attributes:
                  - name: display
                    type: string
                    required_in: create, update
                    description: The full name of the issuing authority, such as `MD University Los Angeles`.
                  - name: extension
                    type: array[json]
                    required_in: create, update
                    description: The issuing authority's short name, the state that issued the license, and whether the license is primary.
                    create_and_update_description: >-
                      The issuing authority's short name, the state that issued the license, and whether the license is primary.<br><br>
                      Put the `issuing-authority-short-name` extension first in the list, with the short name in `valueString`.<br><br>
                      For a license whose `code.text` is `PTAN` or `STATE`, also send the `issuing-authority-state` extension.<br><br>
                      Mark at most one license of each license type as primary with the `license-primary` extension.
                    attributes:
                      - name: url
                        type: string
                        description: Reference that defines the content of this object.
                        enum_options:
                          - value: http://schemas.canvasmedical.com/fhir/extensions/issuing-authority-short-name
                          - value: http://schemas.canvasmedical.com/fhir/extensions/issuing-authority-state
                          - value: http://schemas.canvasmedical.com/fhir/extensions/license-primary
                      - name: valueString
                        type: string
                        description: The string value for the extension. Used for issuing authority short name and state extensions.
                      - name: valueBoolean
                        type: boolean
                        description: The boolean value for the extension. Used for the license-primary extension to indicate if this is the practitioner's primary license.
        search_parameters:
          - name: _id
            type: string
            description: A Canvas-issued unique identifier
          - name: include-non-schedulable-practitioners
            type: boolean
            description: By default, only schedulable practitioners are displayed. Passing this parameter as "true" will return both schedulable and non-schedulable practitioners.
          - name: active
            type: string
            description: Search by `active` status ("true" or "false" - case insensitive). By default if this param is not present, it will return practitioners with `active` set to True ("true").
          - name: name
            type: string
            description: A search that may match any of the string fields in the name, including `family`, `given`, `prefix`, `suffix`, and/or `text`. Partial search is supported.
          - name: email
            type: string
            description: Practitioner user email.
          - name: npi-number
            type: string
            description: Practitioner NPI number.

        endpoints: [create, read, update, search]

        create:
          responses: [201, 400, 401, 403, 405, 422]
          example_request: practitioner-create-request
          example_response: practitioner-create-response
          description: Create Practitioner with provided fields and values.

        read:
          responses: [200, 401, 403, 404]
          example_request: practitioner-read-request
          example_response: practitioner-read-response
          description: Read a Practitioner resource

        update:
          responses: [200, 400, 401, 403, 404, 405, 412, 422]
          example_request: practitioner-update-request
          example_response: practitioner-update-response
          description: Update Practitioner with provided fields and values.

        search:
          responses: [200, 400, 401, 403]
          example_request: practitioner-search-request
          example_response: practitioner-search-response
          description: Search for Practitioner resources
---

<div id="practitioner-create-request">
{% tabs practitioner-create-request %}
{% tab practitioner-create-request curl %}

```sh
curl --request POST \
     --url 'https://fumage-example.canvasmedical.com/Practitioner' \
     --header 'Authorization: Bearer <token>' \
     --header 'accept: application/json' \
     --header 'content-type: application/json' \
     --data '
{
    "resourceType": "Practitioner",
    "extension": [
        {
            "url": "http://schemas.canvasmedical.com/fhir/extensions/practitioner-user-username",
            "valueString": "username123"
        },
        {
            "url": "http://schemas.canvasmedical.com/fhir/extensions/practitioner-personal-meeting-room-link",
            "valueUrl": "https://meet.google.com/room-001"
        },
        {
            "url": "http://schemas.canvasmedical.com/fhir/extensions/practitioner-primary-practice-location",
            "valueReference": {
                "reference": "Location/95b9ac2d-e963-4d7a-b165-7901870f1663",
                "type": "Location"
            }
        },
        {
            "url": "http://schemas.canvasmedical.com/fhir/extensions/practitioner-signature",
            "valueAttachment": {
                "data": "JVBERi0xLjIgCjkgMCBvYmoKPDwKPj4Kc3RyZWFtCkJULyAzMiBUZiggIFlPVVIgVEVYVCBIRVJFICAgKScgRVQKZW5kc3RyZWFtCmVuZG9iago0IDAgb2JqCjw8Ci9UeXBlIC9QYWdlCi9QYXJlbnQgNSAwIFIKL0NvbnRlbnRzIDkgMCBSCj4+CmVuZG9iago1IDAgb2JqCjw8Ci9LaWRzIFs0IDAgUiBdCi9Db3VudCAxCi9UeXBlIC9QYWdlcwovTWVkaWFCb3ggWyAwIDAgMjUwIDUwIF0KPj4KZW5kb2JqCjMgMCBvYmoKPDwKL1BhZ2VzIDUgMCBSCi9UeXBlIC9DYXRhbG9nCj4+CmVuZG9iagp0cmFpbGVyCjw8Ci9Sb290IDMgMCBSCj4+CiUlRU9G"
            }
        },
        {
            "url": "http://schemas.canvasmedical.com/fhir/extensions/roles",
            "extension": [
                {
                    "url": "code",
                    "valueCoding": {
                        "system": "http://schemas.canvasmedical.com/fhir/roles",
                        "code": "RN"
                    }
                },
                {
                    "url": "code",
                    "valueCoding": {
                        "system": "http://schemas.canvasmedical.com/fhir/roles",
                        "code": "MA"
                    }
                },
                {
                    "url": "code",
                    "valueCoding": {
                        "system": "http://schemas.canvasmedical.com/fhir/roles",
                        "code": "CC"
                    }
                }
            ]
        }
    ],
    "identifier": [
        {
            "system": "http://hl7.org/fhir/sid/us-npi",
            "value": "1920301155"
        }
    ],
    "active": true,
    "name": [
        {
            "use": "usual",
            "family": "Jones",
            "given": [
                "Samantha"
            ]
        }
    ],
    "telecom": [
        {
            "system": "phone",
            "value": "5558675309",
            "use": "mobile",
            "rank": 1
        },
        {
            "system": "phone",
            "value": "5551234567",
            "use": "work",
            "rank": 1
        },
        {
            "system": "email",
            "value": "samantha.jones@example.com",
            "use": "work",
            "rank": 1
        }
    ],
    "address": [
        {
            "use": "work",
            "type": "both",
            "line": [
                "1234 Main St"
            ],
            "city": "Los Angeles",
            "state": "CA",
            "postalCode": "94107",
            "country": "United States"
        },
        {
            "use": "work",
            "type": "both",
            "line": [
                "12 Cesar Chavez St"
            ],
            "city": "San Francisco",
            "state": "CA",
            "postalCode": "94110",
            "country": "United States"
        }
    ],
    "birthDate": "1988-10-10",
    "photo": [
        {
            "url": "https://fastly.picsum.photos/id/1064/200/300.jpg?hmac=Joir_QEJYjd2_bmYco64ek_C2TSsfReMcWWcXYsObKI",
            "title": "Profile photo 1 -- sample title"
        },
        {
            "url": "https://fastly.picsum.photos/id/674/200/300.jpg?hmac=kS3VQkm7AuZdYJGUABZGmnNj_3KtZ6Twgb5Qb9ITssY"
        }
    ],
    "qualification": [
        {
            "identifier": [
                {
                    "system": "http://schemas.canvasmedical.com/fhir/extensions/issuing-authority-url",
                    "value": "PRT-01"
                }
            ],
            "code": {
                "text": "License"
            },
            "period": {
                "start": "2020-01-01",
                "end": "2024-05-05"
            },
            "issuer": {
                "display": "MD University Los Angeles",
                "extension": [
                    {
                        "url": "http://schemas.canvasmedical.com/fhir/extensions/issuing-authority-short-name",
                        "valueString": "MDU LA"
                    },
                    {
                        "url": "http://schemas.canvasmedical.com/fhir/extensions/issuing-authority-state",
                        "valueString": "CA"
                    },
                    {
                        "url": "http://schemas.canvasmedical.com/fhir/extensions/license-primary",
                        "valueBoolean": true
                    }
                ]
            }
        }
    ]
}
'
```

{% endtab %}

{% tab practitioner-create-request python %}

```python
import requests

url = "https://fumage-example.canvasmedical.com/Practitioner"

headers = {
    "accept": "application/json",
    "Authorization": "Bearer <token>",
    "content-type": "application/json"
}

payload = {
    "resourceType": "Practitioner",
    "extension": [
        {
            "url": "http://schemas.canvasmedical.com/fhir/extensions/practitioner-user-username",
            "valueString": "username123"
        },
        {
            "url": "http://schemas.canvasmedical.com/fhir/extensions/practitioner-personal-meeting-room-link",
            "valueUrl": "https://meet.google.com/room-001"
        },
        {
            "url": "http://schemas.canvasmedical.com/fhir/extensions/practitioner-primary-practice-location",
            "valueReference": {
                "reference": "Location/95b9ac2d-e963-4d7a-b165-7901870f1663",
                "type": "Location"
            }
        },
        {
            "url": "http://schemas.canvasmedical.com/fhir/extensions/practitioner-signature",
            "valueAttachment": {
                "data": "JVBERi0xLjIgCjkgMCBvYmoKPDwKPj4Kc3RyZWFtCkJULyAzMiBUZiggIFlPVVIgVEVYVCBIRVJFICAgKScgRVQKZW5kc3RyZWFtCmVuZG9iago0IDAgb2JqCjw8Ci9UeXBlIC9QYWdlCi9QYXJlbnQgNSAwIFIKL0NvbnRlbnRzIDkgMCBSCj4+CmVuZG9iago1IDAgb2JqCjw8Ci9LaWRzIFs0IDAgUiBdCi9Db3VudCAxCi9UeXBlIC9QYWdlcwovTWVkaWFCb3ggWyAwIDAgMjUwIDUwIF0KPj4KZW5kb2JqCjMgMCBvYmoKPDwKL1BhZ2VzIDUgMCBSCi9UeXBlIC9DYXRhbG9nCj4+CmVuZG9iagp0cmFpbGVyCjw8Ci9Sb290IDMgMCBSCj4+CiUlRU9G"
            }
        },
        {
            "url": "http://schemas.canvasmedical.com/fhir/extensions/roles",
            "extension": [
                {
                    "url": "code",
                    "valueCoding": {
                        "system": "http://schemas.canvasmedical.com/fhir/roles",
                        "code": "RN"
                    }
                },
                {
                    "url": "code",
                    "valueCoding": {
                        "system": "http://schemas.canvasmedical.com/fhir/roles",
                        "code": "MA"
                    }
                },
                {
                    "url": "code",
                    "valueCoding": {
                        "system": "http://schemas.canvasmedical.com/fhir/roles",
                        "code": "CC"
                    }
                }
            ]
        }
    ],
    "identifier": [
        {
            "system": "http://hl7.org/fhir/sid/us-npi",
            "value": "1920301155"
        }
    ],
    "active": True,
    "name": [
        {
            "use": "usual",
            "family": "Jones",
            "given": [
                "Samantha"
            ]
        }
    ],
    "telecom": [
        {
            "system": "phone",
            "value": "5554320555",
            "use": "mobile",
            "rank": 1
        },
        {
            "system": "phone",
            "value": "333555",
            "use": "work",
            "rank": 1
        },
        {
            "system": "email",
            "value": "samantha.jones@example.com",
            "use": "work",
            "rank": 1
        },
        {
            "system": "email",
            "value": "samantha.jones2@example.com",
            "use": "work",
            "rank": 2
        }
    ],
    "address": [
        {
            "use": "work",
            "line": [
                "1234 Main St"
            ],
            "city": "Los Angeles",
            "state": "CA",
            "postalCode": "94107",
            "country": "United States"
        },
        {
            "use": "work",
            "line": [
                "12 Cesar Chavez St"
            ],
            "city": "San Francisco",
            "state": "CA",
            "postalCode": "94110",
            "country": "United States"
        }
    ],
    "birthDate": "1988-10-10",
    "photo": [
        {
            "url": "https://fastly.picsum.photos/id/1064/200/300.jpg?hmac=Joir_QEJYjd2_bmYco64ek_C2TSsfReMcWWcXYsObKI",
            "title": "Profile photo 1 -- sample title"
        },
        {
            "url": "https://fastly.picsum.photos/id/674/200/300.jpg?hmac=kS3VQkm7AuZdYJGUABZGmnNj_3KtZ6Twgb5Qb9ITssY"
        }
    ],
    "qualification": [
        {
            "identifier": [
                {
                    "system": "http://schemas.canvasmedical.com/fhir/extensions/issuing-authority-url",
                    "value": "PRT-01"
                }
            ],
            "code": {
                "text": "License"
            },
            "period": {
                "start": "2020-01-01",
                "end": "2024-05-05"
            },
            "issuer": {
                "display": "MD University Los Angeles",
                "extension": [
                    {
                        "url": "http://schemas.canvasmedical.com/fhir/extensions/issuing-authority-short-name",
                        "valueString": "MDU LA"
                    },
                    {
                        "url": "http://schemas.canvasmedical.com/fhir/extensions/issuing-authority-state",
                        "valueString": "CA"
                    },
                    {
                        "url": "http://schemas.canvasmedical.com/fhir/extensions/license-primary",
                        "valueBoolean": True
                    }
                ]
            }
        }
    ]
}

response = requests.post(url, json=payload, headers=headers)

print(response.text)
```

{% endtab %}

{% endtabs %}
</div>

<div id="practitioner-create-response">
{% include create-response.html %}
</div>

<div id="practitioner-read-request">
{%  include read-request.html resource_type="Practitioner" %}
</div>

<div id="practitioner-read-response">
{% tabs practitioner-read-response %}
{% tab practitioner-read-response 200 %}

```json
{
    "resourceType": "Practitioner",
    "id": "55096fbcdfb240fd8c999c325304de03",
    "extension": [
        {
            "url": "http://schemas.canvasmedical.com/fhir/extensions/practitioner-user-username",
            "valueString": "username123"
        },
        {
            "url": "http://schemas.canvasmedical.com/fhir/extensions/practitioner-personal-meeting-room-link",
            "valueUrl": "https://meet.google.com/room-001"
        },
        {
            "url": "http://schemas.canvasmedical.com/fhir/extensions/practitioner-primary-practice-location",
            "valueReference": {
                "reference": "Location/95b9ac2d-e963-4d7a-b165-7901870f1663",
                "type": "Location",
                "display": "Canvas Clinic San Francisco"
            }
        },
        {
            "url": "http://schemas.canvasmedical.com/fhir/extensions/practitioner-signature",
            "valueAttachment": {
                "url": "https://fumage-example.canvasmedical.com/Practitioner/55096fbcdfb240fd8c999c325304de03/files/signature"
            }
        },
        {
            "url": "http://schemas.canvasmedical.com/fhir/extensions/roles",
            "extension": [
                {
                    "url": "code",
                    "valueCoding": {
                        "system": "http://schemas.canvasmedical.com/fhir/roles",
                        "code": "RN"
                    }
                },
                {
                    "url": "code",
                    "valueCoding": {
                        "system": "http://schemas.canvasmedical.com/fhir/roles",
                        "code": "MA"
                    }
                },
                {
                    "url": "code",
                    "valueCoding": {
                        "system": "http://schemas.canvasmedical.com/fhir/roles",
                        "code": "CC"
                    }
                }
            ]
        }
    ],
    "identifier": [
        {
            "system": "http://hl7.org/fhir/sid/us-npi",
            "value": "1920301155"
        }
    ],
    "active": true,
    "name": [
        {
            "use": "usual",
            "text": "Samantha Jones",
            "family": "Jones",
            "given": [
                "Samantha"
            ]
        }
    ],
    "telecom": [
        {
            "id": "4fb49223-3d48-4bd6-8125-2ac62208efd6",
            "system": "phone",
            "value": "5554320555",
            "use": "mobile",
            "rank": 1
        },
        {
            "id": "1a7f5403-2d9e-4156-a6e0-16c816e873fd",
            "system": "phone",
            "value": "333555",
            "use": "work",
            "rank": 1
        },
        {
            "id": "2d9490aa-ed57-46ef-8eec-ed5f22c38844",
            "system": "email",
            "value": "samantha.jones@example.com",
            "use": "work",
            "rank": 1
        },
        {
            "id": "4b8369cf-67e7-404d-8abe-51ff6e9ac835",
            "system": "email",
            "value": "samantha.jones2@example.com",
            "use": "work",
            "rank": 2
        }
    ],
    "address": [
        {
            "id": "5e76df8f-36c1-489a-8034-0916c7e8829f",
            "use": "work",
            "line": [
                "1234 Main St"
            ],
            "city": "Los Angeles",
            "state": "CA",
            "postalCode": "94107",
            "country": "United States"
        },
        {
            "id": "33fe0a8f-1140-4ee3-b703-1afe42e8a3d6",
            "use": "work",
            "line": [
                "12 Cesar Chavez St"
            ],
            "city": "San Francisco",
            "state": "CA",
            "postalCode": "94110",
            "country": "United States"
        }
    ],
    "birthDate": "1988-10-10",
    "photo": [
        {
            "url": "https://fastly.picsum.photos/id/1064/200/300.jpg?hmac=Joir_QEJYjd2_bmYco64ek_C2TSsfReMcWWcXYsObKI",
            "title": "Profile photo 1 -- sample title"
        },
        {
            "url": "https://fastly.picsum.photos/id/674/200/300.jpg?hmac=kS3VQkm7AuZdYJGUABZGmnNj_3KtZ6Twgb5Qb9ITssY"
        }
    ],
    "qualification": [
        {
            "identifier": [
                {
                    "system": "http://schemas.canvasmedical.com/fhir/extensions/issuing-authority-url",
                    "value": "PRT-01"
                }
            ],
            "code": {
                "text": "License"
            },
            "period": {
                "start": "2020-01-01",
                "end": "2024-05-05"
            },
            "issuer": {
                "display": "MD University Los Angeles",
                "extension": [
                    {
                        "url": "http://schemas.canvasmedical.com/fhir/extensions/issuing-authority-short-name",
                        "valueString": "MDU LA"
                    },
                    {
                        "url": "http://schemas.canvasmedical.com/fhir/extensions/issuing-authority-state",
                        "valueString": "CA"
                    },
                    {
                        "url": "http://schemas.canvasmedical.com/fhir/extensions/license-primary",
                        "valueBoolean": true
                    }
                ]
            }
        }
    ]
}
```

{% endtab %}
{% tab practitioner-read-response 401 %}

```json
{
  "resourceType": "OperationOutcome",
  "issue": [
    {
      "severity": "error",
      "code": "unknown",
      "details": {
        "text": "Authentication failed"
      }
    }
  ]
}
```

{% endtab %}
{% tab practitioner-read-response 403 %}

```json
{
  "resourceType": "OperationOutcome",
  "issue": [
    {
      "severity": "error",
      "code": "forbidden",
      "details": {
        "text": "Authorization failed"
      }
    }
  ]
}
```

{% endtab %}
{% tab practitioner-read-response 404 %}

```json
{
    "resourceType": "OperationOutcome",
    "issue": [
        {
            "severity": "error",
            "code": "not-found",
            "details": {
                "text": "Unknown Practitioner resource '7d1ce256fcd7408193b0459650937a07'"
            }
        }
    ]
}
```

{% endtab %}
{% endtabs %}
</div>

<div id="practitioner-update-request">
{% tabs practitioner-update-request %}

{% tab practitioner-update-request curl %}

```sh
curl --request PUT \
     --url 'https://fumage-example.canvasmedical.com/Practitioner/<id>' \
     --header 'Authorization: Bearer <token>' \
     --header 'accept: application/json' \
     --header 'content-type: application/json' \
     --data '
{
    "resourceType": "Practitioner",
    "extension": [
        {
            "url": "http://schemas.canvasmedical.com/fhir/extensions/practitioner-personal-meeting-room-link",
            "valueUrl": "https://meet.google.com/room-001"
        },
        {
            "url": "http://schemas.canvasmedical.com/fhir/extensions/practitioner-primary-practice-location",
            "valueReference": {
                "reference": "Location/95b9ac2d-e963-4d7a-b165-7901870f1663",
                "type": "Location"
            }
        },
        {
            "url": "http://schemas.canvasmedical.com/fhir/extensions/practitioner-signature",
            "valueAttachment": {
                "url": "https://canvas-client-media.s3.amazonaws.com/local/signature-cdfkizrj.pdf?AWSAccessKeyId=AKIA5KJ2QWTAU572JXPZ&Signature=ljyujvD4fkgOG7b3SxlIokdDIlQ%3D&Expires=1703596102"
            }
        },
        {
            "url": "http://schemas.canvasmedical.com/fhir/extensions/roles",
            "extension": [
                {
                    "url": "code",
                    "valueCoding": {
                        "system": "http://schemas.canvasmedical.com/fhir/roles",
                        "code": "RN"
                    }
                },
                {
                    "url": "code",
                    "valueCoding": {
                        "system": "http://schemas.canvasmedical.com/fhir/roles",
                        "code": "MA"
                    }
                },
                {
                    "url": "code",
                    "valueCoding": {
                        "system": "http://schemas.canvasmedical.com/fhir/roles",
                        "code": "CC"
                    }
                }
            ]
        }
    ],
    "identifier": [
        {
            "system": "http://hl7.org/fhir/sid/us-npi",
            "value": "1920301155"
        }
    ],
    "active": true,
    "name": [
        {
            "use": "usual",
            "text": "Samantha Jones",
            "family": "Jones",
            "given": [
                "Samantha"
            ]
        }
    ],
    "telecom": [
        {
            "id": "4fb49223-3d48-4bd6-8125-2ac62208efd6",
            "system": "phone",
            "value": "5554320555",
            "use": "mobile",
            "rank": 1
        },
        {
            "id": "1a7f5403-2d9e-4156-a6e0-16c816e873fd",
            "system": "phone",
            "value": "333555",
            "use": "work",
            "rank": 1
        },
        {
            "id": "2d9490aa-ed57-46ef-8eec-ed5f22c38844",
            "system": "email",
            "value": "samantha.jones@example.com",
            "use": "work",
            "rank": 1
        },
        {
            "id": "4b8369cf-67e7-404d-8abe-51ff6e9ac835",
            "system": "email",
            "value": "samantha.jones2@example.com",
            "use": "work",
            "rank": 2
        }
    ],
    "address": [
        {
            "id": "5e76df8f-36c1-489a-8034-0916c7e8829f",
            "use": "work",
            "line": [
                "1234 Main St"
            ],
            "city": "Los Angeles",
            "state": "CA",
            "postalCode": "94107",
            "country": "United States"
        },
        {
            "id": "33fe0a8f-1140-4ee3-b703-1afe42e8a3d6",
            "use": "work",
            "line": [
                "12 Cesar Chavez St"
            ],
            "city": "San Francisco",
            "state": "CA",
            "postalCode": "94110",
            "country": "United States"
        }
    ],
    "birthDate": "1988-10-10",
    "photo": [
        {
            "url": "https://fastly.picsum.photos/id/1064/200/300.jpg?hmac=Joir_QEJYjd2_bmYco64ek_C2TSsfReMcWWcXYsObKI",
            "title": "Profile photo 1 -- sample title"
        },
        {
            "url": "https://fastly.picsum.photos/id/674/200/300.jpg?hmac=kS3VQkm7AuZdYJGUABZGmnNj_3KtZ6Twgb5Qb9ITssY"
        }
    ],
    "qualification": [
        {
            "identifier": [
                {
                    "system": "http://schemas.canvasmedical.com/fhir/extensions/issuing-authority-url",
                    "value": "PRT-01"
                }
            ],
            "code": {
                "text": "License"
            },
            "period": {
                "start": "2020-01-01",
                "end": "2024-05-05"
            },
            "issuer": {
                "display": "MD University Los Angeles",
                "extension": [
                    {
                        "url": "http://schemas.canvasmedical.com/fhir/extensions/issuing-authority-short-name",
                        "valueString": "MDU LA"
                    },
                    {
                        "url": "http://schemas.canvasmedical.com/fhir/extensions/issuing-authority-state",
                        "valueString": "CA"
                    },
                    {
                        "url": "http://schemas.canvasmedical.com/fhir/extensions/license-primary",
                        "valueBoolean": true
                    }
                ]
            }
        }
    ]
}
'
```

{% endtab %}

{% tab practitioner-update-request python %}

```python
import requests

url = "https://fumage-example.canvasmedical.com/Practitioner/<id>"

headers = {
    "accept": "application/json",
    "Authorization": "Bearer <token>",
    "content-type": "application/json"
}

payload = {
    "resourceType": "Practitioner",
    "extension": [
        {
            "url": "http://schemas.canvasmedical.com/fhir/extensions/practitioner-personal-meeting-room-link",
            "valueUrl": "https://meet.google.com/room-001"
        },
        {
            "url": "http://schemas.canvasmedical.com/fhir/extensions/practitioner-primary-practice-location",
            "valueReference": {
                "reference": "Location/95b9ac2d-e963-4d7a-b165-7901870f1663",
                "type": "Location"
            }
        },
        {
            "url": "http://schemas.canvasmedical.com/fhir/extensions/practitioner-signature",
            "valueAttachment": {
                "url": "https://canvas-client-media.s3.amazonaws.com/local/signature-cdfkizrj.pdf?AWSAccessKeyId=AKIA5KJ2QWTAU572JXPZ&Signature=ljyujvD4fkgOG7b3SxlIokdDIlQ%3D&Expires=1703596102"
            }
        },
        {
            "url": "http://schemas.canvasmedical.com/fhir/extensions/roles",
            "extension": [
                {
                    "url": "code",
                    "valueCoding": {
                        "system": "http://schemas.canvasmedical.com/fhir/roles",
                        "code": "RN"
                    }
                },
                {
                    "url": "code",
                    "valueCoding": {
                        "system": "http://schemas.canvasmedical.com/fhir/roles",
                        "code": "MA"
                    }
                },
                {
                    "url": "code",
                    "valueCoding": {
                        "system": "http://schemas.canvasmedical.com/fhir/roles",
                        "code": "CC"
                    }
                }
            ]
        }
    ],
    "identifier": [
        {
            "system": "http://hl7.org/fhir/sid/us-npi",
            "value": "1920301155"
        }
    ],
    "active": True,
    "name": [
        {
            "use": "usual",
            "family": "Jones",
            "given": [
                "Samantha"
            ]
        }
    ],
    "telecom": [
        {
            "id": "4fb49223-3d48-4bd6-8125-2ac62208efd6",
            "system": "phone",
            "value": "5554320555",
            "use": "mobile",
            "rank": 1
        },
        {
            "id": "1a7f5403-2d9e-4156-a6e0-16c816e873fd",
            "system": "phone",
            "value": "333555",
            "use": "work",
            "rank": 1
        },
        {
            "id": "2d9490aa-ed57-46ef-8eec-ed5f22c38844",
            "system": "email",
            "value": "samantha.jones@example.com",
            "use": "work",
            "rank": 1
        },
        {
            "id": "4b8369cf-67e7-404d-8abe-51ff6e9ac835",
            "system": "email",
            "value": "samantha.jones2@example.com",
            "use": "work",
            "rank": 2
        }
    ],
    "address": [
        {
            "id": "5e76df8f-36c1-489a-8034-0916c7e8829f",
            "use": "work",
            "line": [
                "1234 Main St"
            ],
            "city": "Los Angeles",
            "state": "CA",
            "postalCode": "94107",
            "country": "United States"
        },
        {
            "id": "33fe0a8f-1140-4ee3-b703-1afe42e8a3d6",
            "use": "work",
            "line": [
                "12 Cesar Chavez St"
            ],
            "city": "San Francisco",
            "state": "CA",
            "postalCode": "94110",
            "country": "United States"
        }
    ],
    "birthDate": "1988-10-10",
    "photo": [
        {
            "url": "https://fastly.picsum.photos/id/1064/200/300.jpg?hmac=Joir_QEJYjd2_bmYco64ek_C2TSsfReMcWWcXYsObKI",
            "title": "Profile photo 1 -- sample title"
        },
        {
            "url": "https://fastly.picsum.photos/id/674/200/300.jpg?hmac=kS3VQkm7AuZdYJGUABZGmnNj_3KtZ6Twgb5Qb9ITssY"
        }
    ],
    "qualification": [
        {
            "identifier": [
                {
                    "system": "http://schemas.canvasmedical.com/fhir/extensions/issuing-authority-url",
                    "value": "PRT-01"
                }
            ],
            "code": {
                "text": "License"
            },
            "period": {
                "start": "2020-01-01",
                "end": "2024-05-05"
            },
            "issuer": {
                "display": "MD University Los Angeles",
                "extension": [
                    {
                        "url": "http://schemas.canvasmedical.com/fhir/extensions/issuing-authority-short-name",
                        "valueString": "MDU LA"
                    },
                    {
                        "url": "http://schemas.canvasmedical.com/fhir/extensions/issuing-authority-state",
                        "valueString": "CA"
                    },
                    {
                        "url": "http://schemas.canvasmedical.com/fhir/extensions/license-primary",
                        "valueBoolean": True
                    }
                ]
            }
        }
    ]
}

response = requests.put(url, json=payload, headers=headers)

print(response.text)
```

{% endtab %}

{% endtabs %}
</div>

<div id="practitioner-update-response">
{% include update-response.html %}
</div>

<div id="practitioner-search-request">
{% include search-request.html resource_type="Practitioner" search_string="name=Samantha" %}
</div>

<div id="practitioner-search-response">
{% tabs practitioner-search-response %}
{% tab practitioner-search-response 200 %}

```json
{
    "resourceType": "Bundle",
    "type": "searchset",
    "total": 1,
    "link": [
        {
            "relation": "self",
            "url": "/Practitioner?_count=10&_offset=0"
        },
        {
            "relation": "first",
            "url": "/Practitioner?_count=10&_offset=0"
        },
        {
            "relation": "last",
            "url": "/Practitioner?_count=10&_offset=0"
        }
    ],
    "entry": [
        {
            "resource": {
                "resourceType": "Practitioner",
                "id": "55096fbcdfb240fd8c999c325304de03",
                "extension": [
                    {
                        "url": "http://schemas.canvasmedical.com/fhir/extensions/practitioner-user-username",
                        "valueString": "username123"
                    },
                    {
                        "url": "http://schemas.canvasmedical.com/fhir/extensions/practitioner-personal-meeting-room-link",
                        "valueUrl": "https://meet.google.com/room-001"
                    },
                    {
                        "url": "http://schemas.canvasmedical.com/fhir/extensions/practitioner-primary-practice-location",
                        "valueReference": {
                            "reference": "Location/95b9ac2d-e963-4d7a-b165-7901870f1663",
                            "type": "Location",
                            "display": "Canvas Clinic San Francisco"
                        }
                    },
                    {
                        "url": "http://schemas.canvasmedical.com/fhir/extensions/practitioner-signature",
                        "valueAttachment": {
                            "url": "https://fumage-example.canvasmedical.com/Practitioner/55096fbcdfb240fd8c999c325304de03/files/signature"
                        }
                    },
                    {
                        "url": "http://schemas.canvasmedical.com/fhir/extensions/roles",
                        "extension": [
                            {
                                "url": "code",
                                "valueCoding": {
                                    "system": "http://schemas.canvasmedical.com/fhir/roles",
                                    "code": "RN"
                                }
                            },
                            {
                                "url": "code",
                                "valueCoding": {
                                    "system": "http://schemas.canvasmedical.com/fhir/roles",
                                    "code": "MA"
                                }
                            },
                            {
                                "url": "code",
                                "valueCoding": {
                                    "system": "http://schemas.canvasmedical.com/fhir/roles",
                                    "code": "CC"
                                }
                            }
                        ]
                    }
                ],
                "identifier": [
                    {
                        "system": "http://hl7.org/fhir/sid/us-npi",
                        "value": "1920301155"
                    }
                ],
                "active": true,
                "name": [
                    {
                        "use": "usual",
                        "text": "Samantha Jones",
                        "family": "Jones",
                        "given": [
                            "Samantha"
                        ]
                    }
                ],
                "telecom": [
                    {
                        "id": "4fb49223-3d48-4bd6-8125-2ac62208efd6",
                        "system": "phone",
                        "value": "5554320555",
                        "use": "mobile",
                        "rank": 1
                    },
                    {
                        "id": "1a7f5403-2d9e-4156-a6e0-16c816e873fd",
                        "system": "phone",
                        "value": "333555",
                        "use": "work",
                        "rank": 1
                    },
                    {
                        "id": "2d9490aa-ed57-46ef-8eec-ed5f22c38844",
                        "system": "email",
                        "value": "samantha.jones@example.com",
                        "use": "work",
                        "rank": 1
                    },
                    {
                        "id": "4b8369cf-67e7-404d-8abe-51ff6e9ac835",
                        "system": "email",
                        "value": "samantha.jones2@example.com",
                        "use": "work",
                        "rank": 2
                    }
                ],
                "address": [
                    {
                        "id": "5e76df8f-36c1-489a-8034-0916c7e8829f",
                        "use": "work",
                        "line": [
                            "1234 Main St"
                        ],
                        "city": "Los Angeles",
                        "state": "CA",
                        "postalCode": "94107",
                        "country": "United States"
                    },
                    {
                        "id": "33fe0a8f-1140-4ee3-b703-1afe42e8a3d6",
                        "use": "work",
                        "line": [
                            "12 Cesar Chavez St"
                        ],
                        "city": "San Francisco",
                        "state": "CA",
                        "postalCode": "94110",
                        "country": "United States"
                    }
                ],
                "birthDate": "1988-10-10",
                "photo": [
                    {
                        "url": "https://fastly.picsum.photos/id/1064/200/300.jpg?hmac=Joir_QEJYjd2_bmYco64ek_C2TSsfReMcWWcXYsObKI",
                        "title": "Profile photo 1 -- sample title"
                    },
                    {
                        "url": "https://fastly.picsum.photos/id/674/200/300.jpg?hmac=kS3VQkm7AuZdYJGUABZGmnNj_3KtZ6Twgb5Qb9ITssY"
                    }
                ],
                "qualification": [
                    {
                        "identifier": [
                            {
                                "system": "http://schemas.canvasmedical.com/fhir/extensions/issuing-authority-url",
                                "value": "PRT-01"
                            }
                        ],
                        "code": {
                            "text": "License"
                        },
                        "period": {
                            "start": "2020-01-01",
                            "end": "2024-05-05"
                        },
                        "issuer": {
                            "display": "MD University Los Angeles",
                            "extension": [
                                {
                                    "url": "http://schemas.canvasmedical.com/fhir/extensions/issuing-authority-short-name",
                                    "valueString": "MDU LA"
                                },
                                {
                                    "url": "http://schemas.canvasmedical.com/fhir/extensions/issuing-authority-state",
                                    "valueString": "CA"
                                },
                                {
                                    "url": "http://schemas.canvasmedical.com/fhir/extensions/license-primary",
                                    "valueBoolean": true
                                }
                            ]
                        }
                    }
                ]
            }
        }
    ]
}
```

{% endtab %}
{% tab practitioner-search-response 400 %}

```json
{
  "resourceType": "OperationOutcome",
  "issue": [
    {
      "severity": "error",
      "code": "invalid",
      "details": {
        "text": "Bad request"
      }
    }
  ]
}
```

{% endtab %}
{% tab practitioner-search-response 401 %}

```json
{
  "resourceType": "OperationOutcome",
  "issue": [
    {
      "severity": "error",
      "code": "unknown",
      "details": {
        "text": "Authentication failed"
      }
    }
  ]
}
```

{% endtab %}
{% tab practitioner-search-response 403 %}

```json
{
  "resourceType": "OperationOutcome",
  "issue": [
    {
      "severity": "error",
      "code": "forbidden",
      "details": {
        "text": "Authorization failed"
      }
    }
  ]
}
```

{% endtab %}
{% endtabs %}
</div>
