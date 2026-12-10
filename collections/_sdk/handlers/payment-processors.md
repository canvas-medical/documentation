---
title: "Payment Processors"
slug: "handlers-payment-processors"
excerpt: "Framework for defining custom payment processors using the Canvas SDK."
---
The Canvas SDK provides a way to define custom payment processors that enables Canvas to:
* Handle payment-related workflows within the platform
* Integrate with third-party payment providers
* Manage payment methods for patients

Custom payment processors enable flexibility, allowing developers to replace Stripe with other payment providers. 
Currently, only credit card payment processors are supported.


## Payment Processor Handler

All payment processors are implemented as subclasses of the abstract `PaymentProcessor` handler. This defines the base contract for:

* Selecting a processor
* Charging payments
* Listing, adding, and removing payment methods

You can find it in:

```python
from canvas_sdk.handlers.payment_processors.base import PaymentProcessor
```

`PaymentProcessor` is an abstract base that wires up event handling but does not define the methods a plugin needs to implement. You should not subclass it directly — instead, extend one of its typed subclasses. Currently the only supported type is [`CardPaymentProcessor`](#cardpaymentprocessor), which is where the methods you need to define are declared.

---

## CardPaymentProcessor

If your custom processor deals with card payments, extend the `CardPaymentProcessor`, which provides additional structure.

```python
from canvas_sdk.handlers.payment_processors.card import CardPaymentProcessor
```

In the plugin, this is implemented as:

```python
from canvas_sdk.handlers.payment_processors.card import (
    CardPaymentProcessor,
)


class PayTheoryPaymentProcessor(CardPaymentProcessor):
    ...  # Your implementation here
```

Register the class in the `handlers` section of your plugin's `CANVAS_MANIFEST.json`, like any other handler. The base class already declares the events it responds to, so you don't list them yourself.

```json
{
  "components": {
    "handlers": [
      {
        "class": "my_plugin.handlers.payment_processor:PayTheoryPaymentProcessor",
        "description": "Charges cards and manages saved payment methods through Pay Theory."
      }
    ]
  }
}
```

### How Canvas calls your processor

`PaymentProcessor` responds to the six [payment processor events](/sdk/events/#payment-processor-events) and calls a method on your subclass for each one:

| Event | Method Canvas calls | Returns |
|-------|---------------------|---------|
| `REVENUE__PAYMENT_PROCESSOR__LIST` | `metadata()` (implemented for you) | [`PaymentProcessorMetadata`](/sdk/payment-processor-effect/#paymentprocessormetadata) |
| `REVENUE__PAYMENT_PROCESSOR__SELECTED` | [`payment_form`](#payment-form), [`add_card_form`](#add-card-form), or both | [`PaymentProcessorForm`](/sdk/payment-processor-effect/#paymentprocessorform) |
| `REVENUE__PAYMENT_PROCESSOR__CHARGE` | [`charge`](#charging-a-card) | [`CardTransaction`](/sdk/payment-processor-effect/#cardtransaction) |
| `REVENUE__PAYMENT_PROCESSOR__PAYMENT_METHODS__LIST` | [`payment_methods`](#list) | A list of [`PaymentMethod`](/sdk/payment-processor-effect/#paymentmethod) |
| `REVENUE__PAYMENT_PROCESSOR__PAYMENT_METHODS__ADD` | [`add_payment_method`](#add) | [`AddPaymentMethodResponse`](/sdk/payment-processor-effect/#addpaymentmethodresponse) |
| `REVENUE__PAYMENT_PROCESSOR__PAYMENT_METHODS__REMOVE` | [`remove_payment_method`](#remove) | [`RemovePaymentMethodResponse`](/sdk/payment-processor-effect/#removepaymentmethodresponse) |

Every handler has an `identifier`, available as `self.identifier`, that Canvas derives from the handler's module path and class name. Every event after `REVENUE__PAYMENT_PROCESSOR__LIST` carries the `identifier` of the processor it targets, and your methods run only when it matches. Several payment processor plugins can be installed side by side without handling each other's events.

{% include alert.html type="warning" content="Keep your handler's module path and class name stable once the processor is in use. Canvas routes every payment event by <code>identifier</code>, and renaming or moving the class changes it." %}

The handler loads the [`Patient`](/sdk/data-patient/) from the event context and passes it to your methods. Some workflows have no patient context, so `payment_form`, `add_card_form`, `charge`, and `payment_methods` receive `patient=None` there. `add_payment_method` and `remove_payment_method` always receive a patient: when an event arrives without one, Canvas doesn't call them.

#### Which processor charges a stored card

A [`ChargeStoredCard`](/sdk/effect-charge-stored-card/) effect has no user choosing a processor, so Canvas picks one. It sends `REVENUE__PAYMENT_PROCESSOR__LIST` for the `card` payment type and uses the first processor that answers. The built-in Stripe processor is used only when no card processor plugin answers.

- With one card processor plugin installed, every stored-card charge goes to that plugin, including charges for patients whose cards were saved with Stripe. Canvas passes the effect's `payment_card_id` to that plugin's `charge` as `token`, so a Canvas [PaymentCard](/sdk/data-payment-card/) id saved under Stripe won't resolve there.
- With more than one installed, Canvas doesn't define which one answers first. If your plugins use `ChargeStoredCard`, install only one card processor.

---

## Defining a `CardPaymentProcessor`

When implementing a `CardPaymentProcessor`, you must define how Canvas should display forms for adding and charging cards, how to process those payments, and how to manage saved payment methods.

In order to implement a `CardPaymentProcessor`, you should override and implement the following methods grouped into three main categories: 
* Displaying forms
* Charging a card
* Managing payment methods

### Displaying Forms

The forms you return via [`PaymentProcessorForm`](/sdk/payment-processor-effect/#paymentprocessorform) are rendered directly as **inner HTML** within the Canvas application. These forms must define a small contract of JavaScript behaviors to allow Canvas to communicate with them.

These methods define the HTML content that will be rendered inside Canvas to collect card data for payments or adding new cards. They must comply with the [Form Workflow](#form-workflow).

These forms render wherever Canvas collects a card payment or manages saved payment methods, including:

* the **provider UI** — the Revenue module and the patient profile payment/insurance area
* the **Patient Portal** — when a patient makes a payment or manages their saved cards

When a user selects your processor, the `REVENUE__PAYMENT_PROCESSOR__SELECTED` event carries an `intent` that says which form Canvas needs. An intent of `pay` calls `payment_form`, and `add_card` calls `add_card_form`. When the event has no intent, Canvas calls both and receives both forms.

#### Payment Form

Triggered when a user selects the credit card payment option. 
This method should return the HTML form used to collect and tokenize the payment details.

```python
from canvas_sdk.effects.payment_processor import PaymentProcessorForm
from canvas_sdk.templates import render_to_string
from canvas_sdk.v1.data import Patient


def payment_form(self, patient: Patient | None = None) -> PaymentProcessorForm:
    content = render_to_string("templates/payment_form.html")
    return PaymentProcessorForm(intent="pay", content=content)
```

---

#### Add Card Form

Triggered when a user initiates the process of adding a new card to a patient's saved payment methods. 
This method should return the HTML form used to collect and tokenize the new card information.

```python
from canvas_sdk.effects.payment_processor import PaymentProcessorForm
from canvas_sdk.templates import render_to_string
from canvas_sdk.v1.data import Patient


def add_card_form(self, patient: Patient | None = None) -> PaymentProcessorForm:
    content = render_to_string(
        "templates/add_card_form.html",
        {"payor_id": self.api.get_default_payor_id()},
    )
    return PaymentProcessorForm(intent="add_card", content=content)
```

---

### Charging a Card

Handles the actual payment. This method is triggered after tokenization and is responsible for charging the card. It returns a [`CardTransaction`](/sdk/payment-processor-effect/#cardtransaction) effect describing the result of the charge:

```python
from decimal import Decimal
from typing import Any
from canvas_sdk.effects.payment_processor import CardTransaction
from canvas_sdk.v1.data import Patient


def charge(
    self,
    amount: Decimal,
    token: str,
    patient: Patient | None = None,
    **kwargs: Any
) -> CardTransaction:
    payload = {
        "token": token,
        "amount": int(amount * 100),
        "currency": "usd",
        # patient is None when the charge has no patient context
        "metadata": {"patient_id": patient.id if patient else None},
    }
    result = self.api.charge(payload)

    return CardTransaction(
        transaction_id=result["transaction_id"],
        success=True,
        api_response=result,
    )
```

#### Idempotency key

When the charge comes from a [`ChargeStoredCard`](/sdk/effect-charge-stored-card/) effect, the event context carries the effect's `idempotency_key`. Canvas calls `charge` again for a retry with the same key, so preventing a second charge is the processor's job. The key isn't passed to `charge` as an argument. Read it from the event:

```python
from decimal import Decimal
from typing import Any
from canvas_sdk.effects.payment_processor import CardTransaction
from canvas_sdk.v1.data import Patient


def charge(
    self,
    amount: Decimal,
    token: str,
    patient: Patient | None = None,
    **kwargs: Any
) -> CardTransaction:
    # None for charges that didn't come with a key
    idempotency_key = self.event.context.get("idempotency_key")
    result = self.api.charge(
        {"token": token, "amount": int(amount * 100)},
        idempotency_key=idempotency_key,
    )

    return CardTransaction(
        transaction_id=result["transaction_id"],
        success=True,
        api_response=result,
    )
```

#### Additional Context

The `charge` method accepts `**kwargs` which can contain additional context passed from the payment form. This is useful when you need to pass extra information from the tokenization response (e.g., payment method details, transaction metadata) to the charge handler.

The additional context is passed via the second argument of `setToken` in your form's JavaScript (see [Form Workflow](#form-workflow)). Canvas processes the `additional_context` as follows:

| Input Type          | Example              | Passed to `charge` as              |
|---------------------|----------------------|------------------------------------|
| JSON object string  | `'{"key": "value"}'` | `key="value"` (unpacked as kwargs) |
| `None`              | `null`               | `additional_context=None`          |
| Plain string        | `"some text"`        | `additional_context="some text"`   |
| JSON number string  | `"123"`              | `additional_context=123`           |
| JSON boolean string | `"true"`             | `additional_context=True`          |

Example using additional context:

```python
from decimal import Decimal
from typing import Any
from canvas_sdk.effects.payment_processor import (
  CardTransaction,
  PaymentProcessorForm
)
from canvas_sdk.templates import render_to_string
from canvas_sdk.v1.data import Patient

def charge(
    self,
    amount: Decimal,
    token: str,
    patient: Patient | None = None,
    **kwargs: Any
) -> CardTransaction:
    # Access additional context from kwargs
    # If setToken was called with a JSON object like {"zip_code": "60007", "city": "Chicago"},
    # these will be available as kwargs
    zip_code = kwargs.get("zip_code")
    city = kwargs.get("city")

    # Or if a non-dict value was passed, it will be in additional_context
    raw_context = kwargs.get("additional_context")

    # ... rest of implementation
```

---

### Managing Payment Methods

These methods define how Canvas lists, stores, and deletes saved cards associated with a patient.

#### List

Returns the patient's saved cards as a list of [`PaymentMethod`](/sdk/payment-processor-effect/#paymentmethod) effects, which Canvas renders when displaying stored payment methods.

```python
from canvas_sdk.effects.payment_processor import PaymentMethod
from canvas_sdk.v1.data import Patient


def payment_methods(self, patient: Patient | None = None) -> list[PaymentMethod]:
   if patient is None:
       return []

   return [
            PaymentMethod(
                payment_method_id="pm_1",
                brand="Visa",
                expiration_year=2025,
                expiration_month=12,
                card_holder_name="John Doe",
                postal_code="12345",
                card_last_four_digits="1234",
            )
        ]
```

#### Add

Stores a new card for the patient using the tokenized card data and returns an [`AddPaymentMethodResponse`](/sdk/payment-processor-effect/#addpaymentmethodresponse) effect indicating whether the card was saved.

```python
from typing import Any
from canvas_sdk.effects.payment_processor import AddPaymentMethodResponse
from canvas_sdk.v1.data import Patient


def add_payment_method(self, token: str, patient: Patient, **kwargs: Any) -> AddPaymentMethodResponse:
    return AddPaymentMethodResponse(success=True)
```
##### Additional Context

The `add_payment_method` method accepts `**kwargs` which can contain additional context passed from the add card form. This is useful when you need to pass extra information from the tokenization response to the `add_payment_method` handler.

The additional context is passed via the second argument of `setToken` in your form's JavaScript (see [Form Workflow](#form-workflow)). Canvas processes the `additional_context` as follows:

| Input Type          | Example              | Passed to `add_payment_method` as  |
|---------------------|----------------------|------------------------------------|
| JSON object string  | `'{"key": "value"}'` | `key="value"` (unpacked as kwargs) |
| `None`              | `null`               | `additional_context=None`          |
| Plain string        | `"some text"`        | `additional_context="some text"`   |
| JSON number string  | `"123"`              | `additional_context=123`           |
| JSON boolean string | `"true"`             | `additional_context=True`          |

Example using additional context:

```python
from typing import Any
from canvas_sdk.effects.payment_processor import AddPaymentMethodResponse
from canvas_sdk.v1.data import Patient


def add_payment_method(self, token: str, patient: Patient, **kwargs: Any) -> AddPaymentMethodResponse:
    # Access additional context from kwargs
    # If setToken was called with a JSON object like {"zip_code": "60007", "city": "Chicago"},
    # these will be available as kwargs
    zip_code = kwargs.get("zip_code")
    city = kwargs.get("city")

    # Or if a non-dict value was passed, it will be in additional_context
    raw_context = kwargs.get("additional_context")

    # ... rest of implementation
    return AddPaymentMethodResponse(success=True)
```

#### Remove

Deletes the patient's saved card identified by `token` and returns a [`RemovePaymentMethodResponse`](/sdk/payment-processor-effect/#removepaymentmethodresponse) effect indicating whether the card was removed.

```python
from canvas_sdk.effects.payment_processor import RemovePaymentMethodResponse
from canvas_sdk.v1.data import Patient


def remove_payment_method(self, token: str, patient: Patient) -> RemovePaymentMethodResponse:
    return RemovePaymentMethodResponse(success=True)
```

---

## Form Workflow

Payment and Add Card forms are rendered as inner HTML inside Canvas. These forms must implement the following communication contract via JavaScript:

### 1. Notify readiness

This should be called once the form has fully loaded and is ready for user interaction. Canvas waits for this signal to show the form.

```js
window.parent.setFormIsReady();
```

### 2. Submit token after success

Once the card details are validated and tokenized, this method must be called to pass the token back to Canvas.
This token will then be used to charge or store the card.

```js
window.parent.setToken("tok_123abc");
```

You can optionally pass a second argument with additional context that will be forwarded to the `charge` or `add_payment_method` methods. This is useful for passing extra data from the tokenization response:

```js
// Pass additional context as a JSON-serializable object
window.parent.setToken("tok_123abc", { zip_code: "111", city: "Chicago" });

// Or pass the raw tokenization result
const result = await paymentProvider.tokenize(cardDetails);
window.parent.setToken(result.token, result);
```

The additional context is available in the `**kwargs` of `charge` and `add_payment_method`. See [Additional Context](#additional-context) for how Canvas passes each type of value.

### 3. Report validation status

Call this every time the validity of the form changes (e.g., input becomes valid or invalid). 
Canvas uses this to enable or disable the ability to submit the form programmatically.

```js
window.parent.setFormIsValid(true); // or false
```

### 4. Handle errors

Call this to notify Canvas of any form-level errors (e.g., failed tokenization, invalid input). 
The message should help users understand what went wrong.

```js
window.parent.setError("Invalid card details");
```

### 5. Submit button

The HTML form must include a button with `id="submit"`. 
This button is required, should remain hidden from the user, and will be clicked programmatically by Canvas when the form is considered valid and ready to be submitted.

```html
<button type="submit" id="submit" hidden>Submit</button>
```

### 6. Define teardown function

This function will be called automatically when the form is unmounted or replaced. Use it to remove any event listeners or free up memory/resources.

```js
window.teardown = () => {
  // Cleanup listeners, state, etc.
};
```

---

## Tokenization Flow

Tokenization is the process where the sensitive card information is securely transformed into a token that can be safely used by Canvas to perform charges or save cards.

When implementing a payment processor, it's expected that your HTML forms integrate with your provider's frontend SDK to:

- Collect and validate card input
- Tokenize the card using the provider's secure API
- Call `window.parent.setToken(token)` with the result

Canvas does not handle raw card input. Tokenization **must** be handled entirely by the payment provider's frontend tools within the form.

Before building a plugin, ensure:

- Your provider offers secure frontend tokenization
- You can integrate with their JavaScript SDK
- You can submit token data from the form via `setToken`

---

## Example Plugin

For a complete, working reference, see the [PayTheory Payment Processor](/sdk/example-paytheory_payment_processor/) example plugin. It implements a custom `CardPaymentProcessor` that replaces the standard Stripe integration with [Pay Theory](https://paytheory.com), covering tokenization forms, charging, and saved payment method management.
