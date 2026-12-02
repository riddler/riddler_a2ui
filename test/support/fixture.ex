defmodule RiddlerA2UI.Fixture do
  @moduledoc false

  # Patron registration, one screen of every element type the surface
  # maps, in a group, a card and a row, written as a version 2 document.

  alias Riddler.Screens.Document

  @document %{
    "schema_version" => 2,
    "id" => "patron_registration",
    "screens" => [
      %{
        "key" => "patron_details",
        "title" => "Get your library card",
        "elements" => [
          %{"type" => "heading", "key" => "intro", "level" => 2, "text" => "About you"},
          %{
            "type" => "text",
            "key" => "intro_note",
            "style" => "caption",
            "text" => "Hello, {{ context.first_name }}."
          },
          %{
            "type" => "image",
            "key" => "branch_photo",
            "src" => "https://example.org/riverside.png",
            "alt" => "The Riverside branch",
            "size" => "banner",
            "fit" => "cover"
          },
          %{"type" => "divider", "key" => "intro_rule"},
          %{
            "type" => "link",
            "key" => "card_rules",
            "label" => "Card rules",
            "href" => "https://example.org/rules"
          },
          %{
            "type" => "group",
            "key" => "details",
            "title" => "Your details",
            "style" => "card",
            "accessible_label" => "Details",
            "elements" => [
              %{
                "type" => "text_question",
                "key" => "full_name",
                "label" => "Full name",
                "placeholder" => "Ada Lovelace",
                "prefill" => "context.first_name"
              },
              %{
                "type" => "text_question",
                "key" => "birth_date",
                "label" => "Date of birth",
                "format" => "date"
              },
              %{
                "type" => "text_question",
                "key" => "visits",
                "label" => "Visits a month",
                "format" => "integer",
                "style" => "slider",
                "min" => 0,
                "max" => 20,
                "step" => 2
              },
              %{
                "type" => "text_question",
                "key" => "notes",
                "label" => "Anything else",
                "style" => "multiline"
              }
            ]
          },
          %{
            "type" => "group",
            "key" => "choices",
            "elements" => [
              %{
                "type" => "choice_question",
                "key" => "home_branch",
                "label" => "Home branch",
                "select" => "one",
                "default" => "riverside",
                "answer_options" => [
                  %{"value" => "riverside", "label" => "Riverside"},
                  %{"value" => "hilltop", "label" => "Hilltop"}
                ]
              },
              %{
                "type" => "boolean_question",
                "key" => "newsletter",
                "label" => "Send me the newsletter"
              },
              %{
                "type" => "secret_question",
                "key" => "card_pin",
                "label" => "Choose a PIN",
                "required" => true
              }
            ]
          },
          %{
            "type" => "row",
            "key" => "actions",
            "justify" => "space_between",
            "align" => "center",
            "elements" => [
              %{
                "type" => "button",
                "key" => "details_back",
                "label" => "Back",
                "outcome" => "details_back",
                "weight" => 1
              },
              %{
                "type" => "button",
                "key" => "details_next",
                "label" => "Continue",
                "outcome" => "details_submitted",
                "style" => "primary",
                "weight" => 2
              }
            ]
          }
        ]
      }
    ]
  }

  def raw, do: @document

  def document, do: Document.admit(@document)

  def present(root \\ %{"context" => %{"first_name" => "Ada"}}, opts \\ %{}) do
    opts = Map.merge(%{"supports" => ["riddler.screens/2"]}, opts)
    Riddler.Journey.present(document(), {:screen, "patron_details", opts}, root)
  end
end
