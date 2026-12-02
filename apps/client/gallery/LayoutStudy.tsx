import { useState } from "react";
import {
  Checkbox,
  CoverImage,
  ListDetail,
  Pane,
  PreviewCard,
  Properties,
  Select,
  SplitView,
  Stack,
  Tabs,
  WindowDesktop,
  WindowFrame,
} from "@strawberry/ui";
import coast from "../src/assets/coast-postcard.svg";

const sections = [
  { value: "notes", label: "Notebook" },
  { value: "devices", label: "Devices" },
  { value: "commutes", label: "Commutes" },
  { value: "postcard", label: "Postcard" },
] as const;
type Section = (typeof sections)[number]["value"];
const devices = [
  { id: "radio", title: "Bedside radio", preview: "Music", location: "Bedroom" },
  {
    id: "display",
    title: "Kitchen display",
    preview: "Mailbox · Music",
    location: "Kitchen",
  },
];

function Devices() {
  const [id, setId] = useState("radio");
  const device = devices.find((item) => item.id === id) ?? devices[0];

  if (!device) {
    return null;
  }

  return (
    <ListDetail items={devices} selected={id} label="Devices" onSelect={setId}>
      <h2>{device.title}</h2>
      <Properties
        items={[
          { label: "Location", value: device.location },
          { label: "Apps", value: device.preview },
        ]}
      />
    </ListDetail>
  );
}

function Commutes() {
  const [period, setPeriod] = useState<"morning" | "evening">("morning");
  const [following, setFollowing] = useState(false);
  const morning = period === "morning";
  const trips = [
    {
      name: morning ? "Home to work" : "Work to home",
      route: "N Judah",
      destination: morning ? "Embarcadero" : "Ocean Beach",
      minutes: morning ? 4 : 7,
    },
    {
      name: morning ? "Home to school" : "School to home",
      route: "22 Fillmore",
      destination: morning ? "Mission Bay" : "Marina",
      minutes: morning ? 8 : 3,
    },
  ];

  return (
    <SplitView
      sidebar={
        <Pane>
          <Stack>
            <Select
              label="Departure"
              value={period}
              options={[
                { value: "morning", label: "Morning" },
                { value: "evening", label: "Evening" },
              ]}
              onChange={setPeriod}
            />
            <Checkbox
              label="Show following arrival"
              checked={following}
              onChange={setFollowing}
            />
          </Stack>
        </Pane>
      }
    >
      <Pane>
        <Stack>
          <h2>Sample arrivals</h2>
          {trips.map((trip) => (
            <PreviewCard key={trip.route} title={trip.name}>
              <p>
                {trip.route} · {trip.destination}
              </p>
              <strong>{trip.minutes} min</strong>
              {following && <p>Following arrival in {trip.minutes + 12} min</p>}
            </PreviewCard>
          ))}
        </Stack>
      </Pane>
    </SplitView>
  );
}

function Postcard() {
  const [focus, setFocus] = useState<"left" | "center" | "right">("center");

  return (
    <SplitView
      sidebar={
        <Pane>
          <Stack>
            <h2>Coastal afternoon</h2>
            <Select
              label="Crop focus"
              value={focus}
              options={[
                { value: "left", label: "Headland" },
                { value: "center", label: "Coastline" },
                { value: "right", label: "Setting sun" },
              ]}
              onChange={setFocus}
            />
          </Stack>
        </Pane>
      }
    >
      <CoverImage
        src={coast}
        focus={focus}
        alt="A sunset over the Pacific, with pines on a rocky headland."
      />
    </SplitView>
  );
}

export function LayoutStudy() {
  const [section, setSection] = useState<Section>(
    () =>
      sections.find((s) => s.value === new URLSearchParams(location.search).get("view"))
        ?.value ?? "commutes",
  );
  const [open, setOpen] = useState<"layouts" | null>("layouts");

  return (
    <WindowDesktop
      current={open}
      onActivate={setOpen}
      apps={[
        {
          id: "layouts",
          label: "Layouts",
          icon: "kit",
          content: (
            <WindowFrame title="Layout samples" size="wide">
              <Tabs
                label="Layout samples"
                options={sections}
                value={section}
                onChange={setSection}
              >
                {section === "notes" && (
                  <Pane>
                    <Stack>
                      <h2>Coast notebook</h2>
                      <p>
                        Take the N Judah to the end of the line. At Ocean Beach, turn
                        north and follow the shore toward the headland.
                      </p>
                      <Properties
                        items={[
                          { label: "Stop", value: "Judah & La Playa" },
                          { label: "Bring", value: "Field notebook and a windbreaker" },
                        ]}
                      />
                    </Stack>
                  </Pane>
                )}
                {section === "devices" && <Devices />}
                {section === "commutes" && <Commutes />}
                {section === "postcard" && <Postcard />}
              </Tabs>
            </WindowFrame>
          ),
        },
      ]}
    />
  );
}
