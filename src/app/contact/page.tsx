import LegalPage from "@/components/layout/LegalPage";

export default function ContactPage() {
  return (
    <LegalPage title="Contact Us" subtitle="We'd love to hear from you." lastUpdated="">
      <div className="space-y-4">
        {[
          { label: "General Enquiries", value: "info@ortists.com", desc: "Questions about the platform, partnerships, or media" },
          { label: "Support", value: "support@ortists.com", desc: "Help with your orders, account, or disputes" },
        ].map(({ label, value, desc }) => (
          <div
            key={label}
            className="rounded-2xl p-6"
            style={{
              background: "rgba(239,233,222,0.04)",
              border: "1px solid rgba(239,233,222,0.08)",
            }}
          >
            <p className="text-[10px] font-semibold mb-2" style={{ color: "rgba(239,233,222,0.47)" }}>
              {label}
            </p>
            <p className="text-base font-semibold mb-1" style={{ color: "#EFE9DE" }}>{value}</p>
            <p className="text-[12px]" style={{ color: "#8A847A" }}>{desc}</p>
          </div>
        ))}

        <div
          className="rounded-2xl p-6"
          style={{
            background: "rgba(239,233,222,0.04)",
            border: "1px solid rgba(239,233,222,0.08)",
          }}
        >
          <p className="text-[10px] font-semibold mb-2" style={{ color: "rgba(239,233,222,0.47)" }}>
            Company
          </p>
          <p className="text-base font-semibold" style={{ color: "#EFE9DE" }}>Ortists</p>
        </div>

        <div
          className="rounded-2xl p-6"
          style={{
            background: "rgba(239,233,222,0.09)",
            border: "1px solid rgba(239,233,222,0.11)",
          }}
        >
          <p className="text-[13px] font-medium text-white mb-1">Response Time</p>
          <p className="text-[13px]" style={{ color: "#8A847A" }}>
            We aim to respond to all enquiries within <span className="text-white font-medium">1–2 business days</span>. For urgent matters, include &quot;URGENT&quot; in your subject line.
          </p>
        </div>
      </div>
    </LegalPage>
  );
}
