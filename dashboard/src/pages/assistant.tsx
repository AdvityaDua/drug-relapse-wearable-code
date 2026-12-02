import { useState, useRef, useEffect } from "react";
import { useMutation, useQuery, useQueryClient } from "@tanstack/react-query";
import { z } from "zod";
import { Plus, Send, Trash2, MessageSquareText } from "lucide-react";
import { get, request, write } from "../lib/api";
import { pageSchema } from "../lib/schemas";
import { Button } from "../components/ui/button";
import { Textarea } from "../components/ui/fields";
import { Modal } from "../components/ui/dialog";
import { ErrorState, Loading, Empty, Pagination } from "../components/common";
const conversation = z.object({
  id: z.number(),
  title: z.string(),
  created_at: z.string(),
  updated_at: z.string(),
});
const detail = conversation.extend({
  messages: z.array(
    z.object({
      id: z.number(),
      role: z.string(),
      content: z.string(),
      created_at: z.string(),
    }),
  ),
});
export function Assistant() {
  const [selected, setSelected] = useState<number | null>(null);
  const [page, setPage] = useState(1);
  const [message, setMessage] = useState("");
  const [deleting, setDeleting] = useState(false);
  const client = useQueryClient();
  const end = useRef<HTMLDivElement>(null);
  const list = useQuery({
    queryKey: ["conversations", page],
    queryFn: () =>
      get(`/api/chatbot/conversations/?page=${page}`, pageSchema(conversation)),
  });
  const chat = useQuery({
    queryKey: ["conversation", selected],
    queryFn: () => get(`/api/chatbot/conversations/${selected}/`, detail),
    enabled: selected !== null,
  });
  const send = useMutation({
    mutationFn: async () => {
      const body = z
        .object({ message: z.string().trim().min(1).max(4000) })
        .parse({ message });
      return write("/api/chatbot/chat/", {
        ...body,
        ...(selected ? { conversation_id: selected } : {}),
      });
    },
    onSuccess: async (data) => {
      setSelected(data.conversation_id);
      setMessage("");
      client.invalidateQueries({ queryKey: ["conversation"] });
      client.invalidateQueries({ queryKey: ["conversations"] });
    },
  });
  const remove = useMutation({
    mutationFn: () =>
      request(`/api/chatbot/conversations/${selected}/`, { method: "DELETE" }),
    onSuccess: () => {
      setSelected(null);
      setDeleting(false);
      client.invalidateQueries({ queryKey: ["conversations"] });
    },
  });
  useEffect(() => {
    end.current?.scrollIntoView({ block: "nearest" });
  }, [chat.data?.messages.length, send.isPending]);
  return (
    <>
      <div className="page-heading">
        <div>
          <span className="eyebrow">GENERAL GUIDANCE</span>
          <h1>Wellness assistant</h1>
          <p>
            This assistant cannot access patient readings and does not provide
            clinical predictions.
          </p>
        </div>
        <Button
          onClick={() => {
            setSelected(null);
            send.reset();
          }}
        >
          <Plus />
          New conversation
        </Button>
      </div>
      <div className="assistant-notice">
        Avoid entering identifying patient information. This feature uses the
        backend’s configured language model and is not an emergency service.
      </div>
      <div className="assistant-layout">
        <aside className="panel conversation-list">
          <h2>Conversations</h2>
          {list.isLoading ? (
            <Loading />
          ) : list.error ? (
            <ErrorState error={list.error} retry={list.refetch} />
          ) : !list.data?.results.length ? (
            <p className="muted text-sm mt-4">
              Your conversations will appear here.
            </p>
          ) : (
            <>
              {list.data.results.map((c) => (
                <button
                  key={c.id}
                  className={selected === c.id ? "selected" : ""}
                  onClick={() => {
                    setSelected(c.id);
                    send.reset();
                  }}
                >
                  <MessageSquareText size={15} />
                  <span>{c.title || "Untitled conversation"}</span>
                </button>
              ))}
              <Pagination
                page={page}
                setPage={setPage}
                count={list.data.count}
                hasNext={!!list.data.next}
                hasPrevious={!!list.data.previous}
              />
            </>
          )}
        </aside>
        <section className="panel chat-panel">
          <div className="section-header">
            <h2>{chat.data?.title || "A new conversation"}</h2>
            {selected && (
              <Button
                variant="ghost"
                size="icon"
                aria-label="Delete conversation"
                onClick={() => setDeleting(true)}
              >
                <Trash2 />
              </Button>
            )}
          </div>
          <div className="chat-messages">
            {selected && chat.isLoading ? (
              <Loading />
            ) : chat.error ? (
              <ErrorState error={chat.error} retry={chat.refetch} />
            ) : !selected ? (
              <Empty
                title="How can we help?"
                description="Ask a general question about wellbeing or recovery support. The assistant is separate from your patient assessments."
              />
            ) : (
              chat.data?.messages
                .filter((m) => m.role !== "system")
                .map((m) => (
                  <article
                    key={m.id}
                    className={`chat-message ${m.role === "user" ? "chat-user" : ""}`}
                  >
                    <strong>
                      {m.role === "user" ? "You" : "Wellness assistant"}
                    </strong>
                    <p>{m.content}</p>
                  </article>
                ))
            )}
            {send.isPending && (
              <p className="muted text-sm" role="status">
                The assistant is responding…
              </p>
            )}
            <div ref={end} />
          </div>
          {send.error && <ErrorState error={send.error} />}
          <form
            onSubmit={(e) => {
              e.preventDefault();
              if (message.trim() && !send.isPending) send.mutate();
            }}
            className="chat-composer"
          >
            <label htmlFor="message" className="sr-only">
              Message the wellness assistant
            </label>
            <Textarea
              id="message"
              value={message}
              onChange={(e) => setMessage(e.target.value)}
              maxLength={4000}
              placeholder="Ask a general wellness question…"
              required
            />
            <Button type="submit" disabled={send.isPending || !message.trim()}>
              <Send />
              Send
            </Button>
          </form>
          <small className="muted">
            Responses can be inaccurate. Use clinical judgment and established
            care procedures.
          </small>
        </section>
      </div>
      <Modal
        open={deleting}
        onOpenChange={setDeleting}
        title="Delete conversation?"
        description="This permanently removes this conversation and its messages."
      >
        <div className="form-actions mt-6">
          <Button variant="outline" onClick={() => setDeleting(false)}>
            Cancel
          </Button>
          <Button
            variant="destructive"
            disabled={remove.isPending}
            onClick={() => remove.mutate()}
          >
            Delete conversation
          </Button>
        </div>
        {remove.error && (
          <p role="alert" className="form-error">
            {remove.error.message}
          </p>
        )}
      </Modal>
    </>
  );
}
