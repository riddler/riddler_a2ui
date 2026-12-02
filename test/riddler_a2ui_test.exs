defmodule RiddlerA2UITest do
  use ExUnit.Case, async: true

  doctest RiddlerA2UI

  alias RiddlerA2UI.Fixture
  alias RiddlerA2UI.Surface

  # A sentinel no fixture presents: a value the surface must never carry for
  # a secret question.
  @sentinel "SENTINEL-PIN-0000"

  defp surface!(answer, opts \\ []) do
    {:ok, %Surface{} = surface} = RiddlerA2UI.surface(answer, opts)
    surface
  end

  defp components(%Surface{message: %{"createSurface" => %{"components" => components}}}),
    do: Map.new(components, &{&1["id"], &1})

  defp data_model(%Surface{message: %{"createSurface" => %{"dataModel" => data_model}}}),
    do: data_model

  # A presented screen of the given elements, as riddler writes one.
  defp answer(elements, extra \\ %{}) do
    Map.merge(
      %{
        "state" => "screen",
        "screen" => %{
          "key" => "patron_details",
          "title" => nil,
          "elements" => elements,
          "diagnostics" => %{"missing_variables" => [], "undecidable_conditions" => []}
        },
        "moves" => %{"outcomes" => [], "back" => false}
      },
      extra
    )
  end

  describe "surface/2 over a presented patron registration screen" do
    setup do
      {:ok, answer} = Fixture.present()
      surface = surface!(answer)
      %{answer: answer, surface: surface, components: components(surface)}
    end

    # Sabotage: write version "0.9" -> red.
    test "writes one createSurface message at A2UI 1.0 for the basic catalog", %{surface: surface} do
      assert %{
               "version" => "1.0",
               "createSurface" => %{
                 "surfaceId" => "patron_details",
                 "catalogId" => "https://a2ui.org/specification/v1_0/catalogs/basic/catalog.json"
               }
             } = surface.message

      assert map_size(surface.message) == 2
      assert RiddlerA2UI.a2ui_version() == "1.0"
      assert RiddlerA2UI.catalog_id() == surface.message["createSurface"]["catalogId"]
    end

    # Sabotage: leave the root out of the components -> red.
    test "roots the elements in a Column in document order", %{components: components} do
      assert %{"component" => "Column", "children" => children} = components["root"]

      assert children == [
               "e_intro",
               "e_intro_note",
               "e_branch_photo",
               "e_intro_rule",
               "e_card_rules",
               "e_details",
               "e_choices",
               "e_actions"
             ]
    end

    # Sabotage: map a text_question to Text -> red.
    test "maps a text question to a TextField bound under /responses/KEY", %{components: c} do
      assert %{
               "component" => "TextField",
               "label" => "Full name",
               "placeholder" => "Ada Lovelace",
               "variant" => "shortText",
               "value" => %{"@path" => "/responses/full_name"}
             } = c["e_full_name"]

      assert %{"component" => "TextField", "variant" => "longText"} = c["e_notes"]
    end

    # Sabotage: map the date format to a TextField -> red.
    test "maps a date question to a DateTimeInput", %{components: c} do
      assert %{
               "component" => "DateTimeInput",
               "enableDate" => true,
               "enableTime" => false,
               "value" => %{"@path" => "/responses/birth_date"}
             } = c["e_birth_date"]
    end

    # Sabotage: drop the steps computation -> red.
    test "maps a slider question to a Slider", %{components: c} do
      assert %{
               "component" => "Slider",
               "min" => 0,
               "max" => 20,
               "steps" => 10,
               "value" => %{"@path" => "/responses/visits"}
             } = c["e_visits"]
    end

    # Sabotage: write the options without their values -> red.
    test "maps a choice question to a ChoicePicker", %{components: c, surface: surface} do
      assert %{
               "component" => "ChoicePicker",
               "variant" => "mutuallyExclusive",
               "options" => [
                 %{"label" => "Riverside", "value" => "riverside"},
                 %{"label" => "Hilltop", "value" => "hilltop"}
               ],
               "value" => %{"@path" => "/responses/home_branch"}
             } = c["e_home_branch"]

      assert %{"responses" => %{"home_branch" => ["riverside"]}} = data_model(surface)
    end

    # Sabotage: map a boolean_question to a TextField -> red.
    test "maps a boolean question to a CheckBox", %{components: c} do
      assert %{
               "component" => "CheckBox",
               "label" => "Send me the newsletter",
               "value" => %{"@path" => "/responses/newsletter"}
             } = c["e_newsletter"]
    end

    # Sabotage: emit the shortText variant for a secret question -> red.
    test "maps a secret question to an obscured TextField bound like any other",
         %{components: c} do
      assert %{
               "component" => "TextField",
               "label" => "Choose a PIN",
               "variant" => "obscured",
               "value" => %{"@path" => "/responses/card_pin"}
             } = c["e_card_pin"]
    end

    # Sabotage: name the event after the button's key -> red.
    test "maps a button to an action event named by its outcome", %{components: c} do
      assert %{
               "component" => "Button",
               "variant" => "primary",
               "child" => "e_details_nextLabel",
               "action" => %{
                 "event" => %{
                   "name" => "details_submitted",
                   "context" => %{
                     "screen" => "patron_details",
                     "outcome" => "details_submitted",
                     "responses" => %{"@path" => "/responses"}
                   }
                 }
               }
             } = c["e_details_next"]

      assert %{"component" => "Text", "text" => "Continue"} = c["e_details_nextLabel"]
      refute Map.has_key?(c["e_details_back"], "variant")
    end

    # Sabotage: map a card group to a bare Column -> red.
    test "maps a card group to a Card around a Column led by its title", %{components: c} do
      assert %{
               "component" => "Card",
               "child" => "e_detailsColumn",
               "@accessibility" => %{"label" => "Details"}
             } = c["e_details"]

      assert %{"component" => "Column", "children" => children} = c["e_detailsColumn"]
      assert children == ["e_detailsTitle", "e_full_name", "e_birth_date", "e_visits", "e_notes"]
      assert %{"component" => "Text", "text" => "Your details"} = c["e_detailsTitle"]
    end

    # Sabotage: wrap every group in a Card -> red.
    test "maps a plain group to a Column", %{components: c} do
      assert %{"component" => "Column", "children" => children} = c["e_choices"]
      assert children == ["e_home_branch", "e_newsletter", "e_card_pin"]
    end

    # Sabotage: write the row's justify as the document spells it -> red.
    test "maps a row to a Row with justify, align and each child's weight", %{components: c} do
      assert %{
               "component" => "Row",
               "justify" => "spaceBetween",
               "align" => "center",
               "children" => ["e_details_back", "e_details_next"]
             } = c["e_actions"]

      assert %{"weight" => 1} = c["e_details_back"]
      assert %{"weight" => 2} = c["e_details_next"]
    end

    # Sabotage: drop the Markdown heading markers -> red.
    test "maps a heading to a Text after Markdown heading markers", %{components: c} do
      assert %{"component" => "Text", "text" => "## About you"} = c["e_intro"]
    end

    # Sabotage: write every text in the body variant -> red.
    test "maps a text to a Text, the caption style to its caption variant", %{components: c} do
      assert %{"component" => "Text", "text" => "Hello, Ada.", "variant" => "caption"} =
               c["e_intro_note"]
    end

    # Sabotage: leave the image's size hint out -> red.
    test "maps an image to an Image", %{components: c} do
      assert %{
               "component" => "Image",
               "url" => "https://example.org/riverside.png",
               "description" => "The Riverside branch",
               "variant" => "header",
               "fit" => "cover"
             } = c["e_branch_photo"]
    end

    # Sabotage: map a divider to a Text -> red.
    test "maps a divider to a Divider", %{components: c} do
      assert %{"component" => "Divider"} = c["e_intro_rule"]
    end

    # Sabotage: write the link's href as an event -> red.
    test "maps a link to a borderless Button that opens its URL", %{components: c} do
      assert %{
               "component" => "Button",
               "variant" => "borderless",
               "child" => "e_card_rulesLabel",
               "action" => %{
                 "functionCall" => %{
                   "@call" => "openUrl",
                   "args" => %{"url" => "https://example.org/rules"}
                 }
               }
             } = c["e_card_rules"]
    end

    # Sabotage: leave the checks off the questions -> red.
    test "every question checks its finding, which starts valid", %{components: c, surface: s} do
      keys = ~w(full_name birth_date visits notes home_branch newsletter card_pin)

      for key <- keys do
        assert %{"@checks" => [%{"condition" => %{"@path" => path}}]} = c["e_" <> key]
        assert path == "/findings/" <> key
      end

      assert data_model(s)["findings"] == Map.new(keys, &{&1, %{"valid" => true}})
    end

    # Sabotage: list nothing for the screen title -> red.
    test "lists the title it does not draw", %{surface: surface} do
      assert surface.unmapped == [
               %{"key" => nil, "type" => "title", "reason" => "the surface draws no screen title"}
             ]
    end

    # Sabotage: give a card group's Column the element's own id -> red.
    test "every component id is unique and every child it names exists", %{surface: surface} do
      components = surface.message["createSurface"]["components"]
      ids = Enum.map(components, & &1["id"])
      assert ids == Enum.uniq(ids)

      named =
        Enum.flat_map(components, fn component ->
          List.wrap(component["children"]) ++ List.wrap(component["child"])
        end)

      assert named -- ids == []
    end
  end

  describe "a secret question" do
    # Sabotage: write the response the root holds for a secret question into
    # the data model -> red.
    test "carries no value anywhere in the written surface, whatever the root holds" do
      root = %{
        "context" => %{"first_name" => "Ada"},
        "responses" => %{"card_pin" => @sentinel, "full_name" => "Ada Lovelace"}
      }

      {:ok, answer} = Fixture.present(root)
      surface = surface!(answer)
      encoded = JSON.encode!(surface.message)

      refute encoded =~ @sentinel
      refute Map.has_key?(data_model(surface)["responses"], "card_pin")
      assert %{"variant" => "obscured"} = components(surface)["e_card_pin"]
      assert data_model(surface)["responses"]["full_name"] == "Ada Lovelace"
    end

    # Sabotage: prefill a secret question's value from the element -> red.
    test "is never prefilled, even from an answer that carries a value for it" do
      smuggled =
        answer([
          %{
            "type" => "secret_question",
            "key" => "card_pin",
            "label" => "Choose a PIN",
            "held" => true,
            "value" => @sentinel
          }
        ])

      surface = surface!(smuggled)
      refute JSON.encode!(surface.message) =~ @sentinel
      assert data_model(surface)["responses"] == %{}
    end

    # Sabotage: skip dropping the responses at a secret question's key -> red.
    test "carries no value where an obscured field is bound, whichever element writes it" do
      text = %{
        "type" => "text_question",
        "key" => "card_pin",
        "label" => "PIN",
        "value" => @sentinel
      }

      secret = %{
        "type" => "secret_question",
        "key" => "card_pin",
        "label" => "PIN",
        "held" => false
      }

      nested = %{"type" => "row", "key" => "pair", "elements" => [secret]}

      for elements <- [
            [text, secret],
            [secret, text],
            [text, %{"type" => "group", "key" => "box", "elements" => [nested]}]
          ] do
        surface = surface!(answer(elements))
        refute JSON.encode!(surface.message) =~ @sentinel
        refute Map.has_key?(data_model(surface)["responses"], "card_pin")
      end
    end

    # Sabotage: refuse a screen that shows a secret question -> red.
    test "does not refuse the screen" do
      {:ok, answer} = Fixture.present()
      assert {:ok, %Surface{}} = RiddlerA2UI.surface(answer)
    end
  end

  describe "elements it cannot map" do
    # Sabotage: drop an element of an unknown type without listing it -> red.
    test "are listed, never dropped silently" do
      surface =
        answer([
          %{"type" => "library_card_preview", "key" => "card_preview"},
          %{"type" => "row", "key" => "pair", "elements" => [%{"type" => "map_pin"}]},
          %{
            "type" => "text_question",
            "key" => "visits",
            "label" => "Visits",
            "format" => "integer",
            "style" => "slider"
          },
          %{"type" => "divider", "key" => "rule"}
        ])
        |> surface!()

      assert surface.unmapped == [
               %{
                 "key" => "card_preview",
                 "type" => "library_card_preview",
                 "reason" => "the basic catalog has no component for this element type"
               },
               %{"key" => nil, "type" => "map_pin", "reason" => "the element carries no key"},
               %{
                 "key" => "visits",
                 "type" => "text_question",
                 "reason" => "a slider needs a numeric max"
               }
             ]

      assert components(surface)["root"]["children"] == ["e_pair", "e_rule"]
      assert components(surface)["e_pair"]["children"] == []
    end

    # Sabotage: list nothing for the back move or the progress -> red.
    test "lists the back move and the progress it does not draw" do
      surface =
        answer([], %{
          "moves" => %{"outcomes" => [], "back" => true},
          "progress" => %{"step" => 1, "of" => 3}
        })
        |> surface!()

      assert Enum.map(surface.unmapped, & &1["type"]) == ["back", "progress"]
    end

    # Sabotage: list an element that is not a map with a key read from it -> red.
    test "lists an element that is not a map" do
      surface = surface!(answer(["a stray string"]))
      assert [%{"key" => nil, "type" => nil}] = surface.unmapped
    end
  end

  describe "the other mappings" do
    # Sabotage: write the time format with enableDate -> red.
    test "maps the time and datetime formats to a DateTimeInput with bounds" do
      c =
        answer([
          %{
            "type" => "text_question",
            "key" => "pickup_time",
            "label" => "Time",
            "format" => "time"
          },
          %{
            "type" => "text_question",
            "key" => "visit_at",
            "label" => "When",
            "format" => "datetime",
            "min" => "2026-01-01T09:00:00",
            "max" => "2026-12-31T17:00:00"
          }
        ])
        |> surface!()
        |> components()

      assert %{"enableDate" => false, "enableTime" => true} = c["e_pickup_time"]

      assert %{
               "enableDate" => true,
               "enableTime" => true,
               "min" => "2026-01-01T09:00:00",
               "max" => "2026-12-31T17:00:00"
             } = c["e_visit_at"]
    end

    # Sabotage: write the number format as shortText -> red.
    test "maps a numeric question without the slider style to a number TextField" do
      c =
        answer([
          %{"type" => "text_question", "key" => "age", "label" => "Age", "format" => "number"}
        ])
        |> surface!()
        |> components()

      assert %{"component" => "TextField", "variant" => "number"} = c["e_age"]
    end

    # Sabotage: write steps for an increment that does not divide the range -> red.
    test "writes a slider's steps only where its increment divides the range" do
      c =
        answer([
          %{
            "type" => "text_question",
            "key" => "rating",
            "label" => "Rating",
            "format" => "number",
            "style" => "slider",
            "max" => 10,
            "step" => 3
          }
        ])
        |> surface!()
        |> components()

      assert %{"component" => "Slider", "min" => 0, "max" => 10} = c["e_rating"]
      refute Map.has_key?(c["e_rating"], "steps")
    end

    # Sabotage: write a many-select question as mutuallyExclusive -> red.
    test "maps a many-select choice to multipleSelection and carries its values" do
      surface =
        answer([
          %{
            "type" => "choice_question",
            "key" => "interests",
            "label" => "Interests",
            "select" => "many",
            "searchable" => true,
            "answer_options" => [%{"value" => "maps", "label" => "Maps"}],
            "value" => ["maps"]
          },
          %{"type" => "boolean_question", "key" => "adult", "label" => "Over 18", "value" => true}
        ])
        |> surface!()

      assert %{"variant" => "multipleSelection", "filterable" => true} =
               components(surface)["e_interests"]

      assert data_model(surface)["responses"] == %{"interests" => ["maps"], "adult" => true}
    end

    # Sabotage: write a level 6 heading with six markers -> red.
    test "writes a heading level outside one to five at the nearest of them" do
      c =
        answer([
          %{"type" => "heading", "key" => "deep", "level" => 6, "text" => "Deep"},
          %{"type" => "heading", "key" => "odd", "level" => "two", "text" => "Odd"},
          %{"type" => "text", "key" => "plain", "text" => "Plain"},
          %{"type" => "image", "key" => "photo", "src" => "/p.png", "alt" => ""}
        ])
        |> surface!()
        |> components()

      assert c["e_deep"]["text"] == "##### Deep"
      assert c["e_odd"]["text"] == "# Odd"
      refute Map.has_key?(c["e_plain"], "variant")

      assert c["e_photo"] == %{
               "id" => "e_photo",
               "component" => "Image",
               "url" => "/p.png",
               "description" => ""
             }
    end

    # Sabotage: write a weight on a child that is not a row's -> red.
    test "writes a weight only on a row's child, and a title on a plain group" do
      c =
        answer([
          %{
            "type" => "group",
            "key" => "box",
            "title" => "Box",
            "accessible_description" => "A box",
            "elements" => [%{"type" => "divider", "key" => "line", "weight" => 3}]
          },
          %{
            "type" => "row",
            "key" => "bare",
            "elements" => [%{"type" => "divider", "key" => "gap"}]
          }
        ])
        |> surface!()
        |> components()

      refute Map.has_key?(c["e_line"], "weight")

      assert %{
               "component" => "Column",
               "children" => ["e_boxTitle", "e_line"],
               "@accessibility" => %{"description" => "A box"}
             } = c["e_box"]

      refute Map.has_key?(c["e_bare"], "justify")
      refute Map.has_key?(c["e_bare"], "align")
    end
  end

  describe "surface/2 refuses" do
    # Sabotage: answer a surface for a waiting state -> red.
    test "an answer that is not a screen" do
      assert RiddlerA2UI.surface(%{"state" => "waiting", "reason" => "unsupported_elements"}) ==
               {:error, :not_a_screen}

      assert RiddlerA2UI.surface(%{"state" => "done"}) == {:error, :not_a_screen}
      assert RiddlerA2UI.surface("screen") == {:error, :not_a_screen}
      assert RiddlerA2UI.surface(answer([]), surface_id: 7) == {:error, :not_a_screen}
    end

    # Sabotage: ignore the surface_id option -> red.
    test "nothing for a surface id the host names" do
      surface = surface!(answer([]), surface_id: "patron_details_2")
      assert surface.surface_id == "patron_details_2"
      assert surface.message["createSurface"]["surfaceId"] == "patron_details_2"
    end
  end

  describe "findings_update/3" do
    setup do
      {:ok, answer} = Fixture.present()
      %{answer: answer}
    end

    # Sabotage: write the findings as a createSurface -> red.
    test "writes a submit's findings as one data model update", %{answer: answer} do
      root = %{"context" => %{}, "responses" => %{"full_name" => "Ada"}}

      {:error, findings} =
        Riddler.Screens.validate_screen(Fixture.document(), "patron_details", root)

      assert Enum.any?(findings, &(&1.element_key == "card_pin"))

      {:ok, %Surface{message: message, unmapped: []}} =
        RiddlerA2UI.findings_update(answer, findings)

      assert %{
               "version" => "1.0",
               "updateDataModel" => %{
                 "surfaceId" => "patron_details",
                 "path" => "/findings",
                 "value" => value
               }
             } = message

      assert %{"valid" => false, "code" => "response.required"} = value["card_pin"]
      assert value["full_name"] == %{"valid" => true}
    end

    # Sabotage: prefer the package's message over the author's -> red.
    test "shows the author's message where the finding carries one", %{answer: answer} do
      findings = [
        %{
          "code" => "response.required",
          "message" => "A response is required.",
          "element_key" => "full_name",
          "author_message" => "Tell us your name."
        },
        %{"code" => "response.required", "message" => "Required.", "element_key" => "notes"}
      ]

      {:ok, %Surface{message: %{"updateDataModel" => %{"value" => value}}}} =
        RiddlerA2UI.findings_update(answer, findings, surface_id: "s1")

      assert value["full_name"] == %{
               "valid" => false,
               "code" => "response.required",
               "message" => "Tell us your name."
             }

      assert value["notes"]["message"] == "Required."
    end

    # Sabotage: drop a finding that names no question without listing it -> red.
    test "lists a finding it cannot place", %{answer: answer} do
      findings = [
        %Riddler.Finding{code: "a.one", message: "one", element_key: "full_name"},
        %Riddler.Finding{code: "a.two", message: "two", element_key: "full_name"},
        %Riddler.Finding{code: "a.three", message: "three", element_key: nil},
        %Riddler.Finding{code: "a.four", message: "four", element_key: "intro"}
      ]

      {:ok, %Surface{unmapped: unmapped, message: message}} =
        RiddlerA2UI.findings_update(answer, findings)

      assert message["updateDataModel"]["value"]["full_name"]["code"] == "a.one"

      assert unmapped == [
               %{
                 "key" => "full_name",
                 "type" => "finding",
                 "reason" => "the question already shows a finding (a.two)"
               },
               %{
                 "key" => nil,
                 "type" => "finding",
                 "reason" => "the finding names no question on this screen (a.three)"
               },
               %{
                 "key" => "intro",
                 "type" => "finding",
                 "reason" => "the finding names no question on this screen (a.four)"
               }
             ]
    end

    # Sabotage: accept a list holding something that is not a finding -> red.
    test "refuses what is not a list of findings, and an answer that is not a screen",
         %{answer: answer} do
      assert RiddlerA2UI.findings_update(answer, [:required]) == {:error, :not_findings}
      assert RiddlerA2UI.findings_update(answer, %{}) == {:error, :not_findings}
      assert RiddlerA2UI.findings_update(%{"state" => "done"}, []) == {:error, :not_a_screen}
    end
  end
end
