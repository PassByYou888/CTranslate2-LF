// ============================================================================
//  ct2_lf_service - LingoFuse IPC front end of the locally built CTranslate2.
//
//  One process loads the OPUS-MT models once and answers the CT2-LF v1 API
//  over a LingoFuse endpoint (default ipc:ct2, App "CT2"):
//
//      translate         {"text":"...","model":"auto","options":{...}}
//      translate_batch   {"texts":["...","..."],"model":"auto","options":{...}}
//      list_models       {}
//      info              {}
//      tokenize          {"text":"...","model":"auto"}
//      shutdown          {}
//
//  Wire convention (same as laya.cpp lf_service): the request and response are
//  UTF-8 JSON bytes followed by a single NUL, written through
//  LF_ReadStringBytes / LF_WriteStringBytes.
//
//  Envelope:
//      success  {"ok":true,"v":1,"api":"translate","data":{...},"meta":{...}}
//      failure  {"ok":false,"v":1,"api":"translate",
//                "error":{"code":"...","message":"..."},"meta":{...}}
//
//  Raw text goes in, raw text comes out: SentencePiece tokenization, the
//  marian target-language prefix (>>cmn_Hans<< for en-zh), direction detection
//  and model lifetime all stay inside this service.
// ============================================================================

#include <ctranslate2/translator.h>
#include <ctranslate2/models/model.h>
#include <ctranslate2/devices.h>

#include <sentencepiece_processor.h>

#include "LingoFuse.h"
#include "json.hpp"

#include <algorithm>
#include <atomic>
#include <cctype>
#include <chrono>
#include <csignal>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <filesystem>
#include <fstream>
#include <iostream>
#include <iterator>
#include <map>
#include <memory>
#include <mutex>
#include <stdexcept>
#include <string>
#include <thread>
#include <vector>

#ifdef _WIN32
#include <windows.h>
#endif

namespace {

using json = nlohmann::json;
namespace fs = std::filesystem;

constexpr const char* kServiceName = "CT2";
constexpr const char* kServiceDesc = "CT2-LF CTranslate2 translation service";
constexpr const char* kDefaultEndpoint = "ipc:ct2";
constexpr const char* kServiceVersion = "0.3.0";
constexpr int kProtocolVersion = 1;

// Build variant injected by CMake: CT2LF_BACKEND_NAME is "cpu" or "gpu";
// CT2LF_GPU_BUILD is defined only when linked against the CUDA build of
// ctranslate2 (which also carries the CPU/Ruy backend, so it can fall back).
#ifndef CT2LF_BACKEND_NAME
#define CT2LF_BACKEND_NAME "cpu"
#endif
#ifdef CT2LF_GPU_BUILD
constexpr bool kGpuBuild = true;
#else
constexpr bool kGpuBuild = false;
#endif
constexpr const char* kBackendVariant = CT2LF_BACKEND_NAME;
constexpr const char* kCt2RevisionId = "767f1168";

std::string ct2_revision_label() {
    return std::string(kCt2RevisionId) +
           (kGpuBuild ? " (CUDA 12.6 build, CPU/Ruy fallback)"
                      : " (local CPU/Ruy build)");
}

constexpr size_t kDefaultBeamSize = 4;
constexpr float kDefaultRepetitionPenalty = 1.15f;
constexpr size_t kDefaultMaxDecodingLength = 256;
constexpr size_t kMaxBatchTexts = 256;

std::atomic<bool> g_running{true};
std::atomic<int64_t> g_request_count{0};
std::atomic<int64_t> g_error_count{0};

std::string g_endpoint = kDefaultEndpoint;
std::string g_app_name = kServiceName;
fs::path g_models_root;
// Requested via --backend: "auto" | "cpu" | "gpu". Selected backend: "cpu" | "cuda".
std::string g_backend_requested = "auto";
std::string g_backend = "cpu";
std::string g_backend_note;          // why auto resolved to this backend
// Requested via --compute-type: "auto" or an explicit ct2 type. Resolved type
// is stored in g_compute_type once the first translator is created.
std::string g_compute_type_requested = "auto";
std::string g_compute_type = "auto";
bool g_compute_resolved = false;
std::string g_device_label = "cpu";  // "cpu" or "cuda:<index>"
int g_gpu_index = 0;
int g_cuda_device_count = 0;
bool g_cuda_available = false;
int g_inter_threads = 2;
int g_intra_threads = 4;
int64_t g_start_ms = 0;
std::string g_last_error;
bool g_auto_fetch = true;              // fetch missing default models on startup
std::string g_auto_fetch_note = "enabled (default)";
std::string g_model_source = "modelscope";  // modelscope | hf
bool g_models_ready = false;           // set after startup model scan

int64_t now_ms() {
    return std::chrono::duration_cast<std::chrono::milliseconds>(
               std::chrono::steady_clock::now().time_since_epoch())
        .count();
}

// ---------------------------------------------------------------- errors
struct ApiError : std::runtime_error {
    std::string code;
    ApiError(std::string code_, const std::string& message)
        : std::runtime_error(message), code(std::move(code_)) {}
};

// ---------------------------------------------------------------- payload io
std::string read_call(void* hnd) {
    const int64_t size = LF_GetSize(static_cast<TDataHnd>(hnd));
    if (size <= 0) return std::string();
    std::string text(static_cast<size_t>(size) + 1, '\0');
    const int64_t got =
        LF_ReadStringBytes(static_cast<TDataHnd>(hnd), text.data(), static_cast<int64_t>(text.size()));
    if (got <= 0) {
        // Fall back to raw buffer read for payloads without a trailing NUL.
        const int64_t n = size > static_cast<int64_t>(text.size()) ? static_cast<int64_t>(text.size()) : size;
        LF_SetPos(static_cast<TDataHnd>(hnd), 0);
        const int64_t raw = LF_ReadBuffer(static_cast<TDataHnd>(hnd), text.data(), n);
        if (raw <= 0) return std::string();
        text.resize(static_cast<size_t>(raw));
    } else {
        text.resize(static_cast<size_t>(got));
    }
    while (!text.empty() && (text.back() == '\0' || text.back() == '\n' || text.back() == '\r'))
        text.pop_back();
    return text;
}

void write_call(void* hnd, const std::string& text) {
    LF_SetPos(static_cast<TDataHnd>(hnd), 0);
    LF_WriteStringBytes(static_cast<TDataHnd>(hnd), text.data(), static_cast<int64_t>(text.size()));
}

// ---------------------------------------------------------------- envelopes
json meta_for(const std::string& api, double elapsed_ms) {
    json m;
    m["elapsed_ms"] = elapsed_ms;
    m["ts"] = static_cast<int64_t>(std::chrono::system_clock::to_time_t(std::chrono::system_clock::now()));
    m["api"] = api;
    return m;
}

std::string ok_envelope(const std::string& api, const json& data, double elapsed_ms) {
    json out;
    out["ok"] = true;
    out["v"] = kProtocolVersion;
    out["api"] = api;
    out["data"] = data.is_null() ? json::object() : data;
    out["meta"] = meta_for(api, elapsed_ms);
    return out.dump();
}

std::string error_envelope(const std::string& api, const std::string& code, const std::string& message,
                           double elapsed_ms) {
    json out;
    out["ok"] = false;
    out["v"] = kProtocolVersion;
    out["api"] = api;
    out["error"] = {{"code", code}, {"message", message}};
    out["meta"] = meta_for(api, elapsed_ms);
    return out.dump();
}

// ---------------------------------------------------------------- request
// Accepts both the loose form {"text":...} and the laya-style wrapper
// {"v":1,"seq":N,"data":{"text":...}}.
struct request {
    json params = json::object();
    bool bad = false;
    std::string bad_message;
};

request parse_request(const std::string& text) {
    request r;
    if (text.empty()) return r;
    json body;
    try {
        body = json::parse(text);
    } catch (const std::exception& e) {
        r.bad = true;
        r.bad_message = std::string("request body is not JSON: ") + e.what();
        return r;
    }
    if (!body.is_object()) {
        r.bad = true;
        r.bad_message = "request body must be a JSON object";
        return r;
    }
    if (body.contains("data") && body["data"].is_object()) {
        r.params = body["data"];
    } else {
        for (auto it = body.begin(); it != body.end(); ++it) {
            if (it.key() != "v" && it.key() != "seq") r.params[it.key()] = it.value();
        }
    }
    return r;
}

// ---------------------------------------------------------------- backend
std::string lower_ascii(std::string s) {
    for (char& c : s) c = static_cast<char>(std::tolower(static_cast<unsigned char>(c)));
    return s;
}

// True when the CUDA backend can actually be used right now. On a CPU-only
// build this is always false; on the CUDA build it asks CTranslate2, which
// loads the driver/runtime and enumerates devices (returns 0 when no GPU).
bool probe_cuda(std::string& why) {
    g_cuda_device_count = 0;
#ifdef CT2LF_GPU_BUILD
    try {
        g_cuda_device_count = ctranslate2::get_device_count(ctranslate2::Device::CUDA);
        if (g_cuda_device_count > 0) return true;
        why = "CTranslate2 reports 0 CUDA devices (no NVIDIA GPU / driver)";
    } catch (const std::exception& e) {
        why = std::string("CUDA runtime error: ") + e.what();
    }
    return false;
#else
    why = "CPU-only build (this executable has no CUDA backend; use the gpu variant)";
    return false;
#endif
}

// Returns false with err set when the requested backend is unavailable.
bool select_backend(const std::string& requested, std::string& err) {
    const std::string req = lower_ascii(requested);
    if (req == "auto") {
        std::string why;
        if (probe_cuda(why)) {
            g_cuda_available = true;
            g_backend = "cuda";
            g_device_label = "cuda:" + std::to_string(g_gpu_index);
            g_backend_note = "CUDA probe: " + std::to_string(g_cuda_device_count) + " device(s) visible";
        } else {
            g_cuda_available = false;
            g_backend = "cpu";
            g_device_label = "cpu";
            g_backend_note = "CUDA probe: " + why;
        }
        return true;
    }
    if (req == "cpu") {
        g_backend = "cpu";
        g_device_label = "cpu";
        g_backend_note = "forced by --backend cpu";
        // Still probe so info can report available_backends honestly.
        std::string why;
        g_cuda_available = probe_cuda(why);
        return true;
    }
    if (req == "gpu" || req == "cuda") {
        std::string why;
        if (!probe_cuda(why)) {
            err = "GPU backend requested but CUDA is not usable in this process: " + why +
                  "\n  hint: use --backend cpu or --backend auto; on a CUDA build start the gpu variant.";
            return false;
        }
        g_cuda_available = true;
        if (g_gpu_index < 0 || g_gpu_index >= g_cuda_device_count) {
            err = "gpu index " + std::to_string(g_gpu_index) + " is out of range (" +
                  std::to_string(g_cuda_device_count) + " CUDA device(s) visible)";
            return false;
        }
        g_backend = "cuda";
        g_device_label = "cuda:" + std::to_string(g_gpu_index);
        g_backend_note = "forced by --backend gpu";
        return true;
    }
    err = "unknown backend: " + requested + " (expected auto, cpu or gpu)";
    return false;
}

// ---------------------------------------------------------------- models
struct ModelEntry {
    std::string id;
    std::string direction;  // "<src>-<dst>" e.g. "en-zh"; "" for models without a direction
    std::string prefix;     // token prepended to source pieces ("" or ">>cmn_Hans<<")
    std::vector<std::string> aliases;
    fs::path dir;
    std::unique_ptr<sentencepiece::SentencePieceProcessor> source_spm;
    std::unique_ptr<sentencepiece::SentencePieceProcessor> target_spm;
    std::unique_ptr<ctranslate2::Translator> translator;
};

std::mutex g_model_mu;
std::vector<std::shared_ptr<ModelEntry>> g_models;
std::map<std::string, std::shared_ptr<ModelEntry>> g_by_name;  // id, direction and aliases

bool is_lang_code(const std::string& s) {
    if (s.size() < 2 || s.size() > 3) return false;
    for (char c : s)
        if (c < 'a' || c > 'z') return false;
    return true;
}

// Recognises a trailing "<src>-<dst>" pair of 2-3 letter language codes:
// "opus-mt-en-zh" -> "en-zh", "m2m100_418M-fr-de" -> "fr-de". Anything else
// (e.g. "nllb-200-distilled-600M") yields "" and can still be addressed by id
// or by a ct2lf_model.json sidecar.
std::string direction_of(const std::string& id) {
    std::vector<std::string> parts;
    size_t start = 0;
    while (start <= id.size()) {
        const size_t pos = id.find('-', start);
        if (pos == std::string::npos) {
            parts.push_back(id.substr(start));
            break;
        }
        parts.push_back(id.substr(start, pos - start));
        start = pos + 1;
    }
    if (parts.size() >= 2 && is_lang_code(parts[parts.size() - 2]) && is_lang_code(parts[parts.size() - 1]))
        return parts[parts.size() - 2] + "-" + parts[parts.size() - 1];
    return "";
}

std::string prefix_of(const std::string& direction) {
    if (direction == "en-zh") return ">>cmn_Hans<<";
    return "";
}

// Optional sidecar "<model dir>/ct2lf_model.json":
//   {"direction":"en-zh","prefix":">>cmn_Hans<<","aliases":["en","zh"]}
// Any subset of fields may be present; it overrides name inference.
void apply_sidecar(ModelEntry& e) {
    const fs::path meta = e.dir / "ct2lf_model.json";
    std::error_code ec;
    if (!fs::exists(meta, ec)) return;
    std::string text;
    {
        std::ifstream in(meta, std::ios::binary);
        if (!in) return;
        text.assign(std::istreambuf_iterator<char>(in), std::istreambuf_iterator<char>());
    }
    try {
        const json j = json::parse(text);
        if (!j.is_object()) return;
        if (j.contains("direction") && j["direction"].is_string())
            e.direction = j["direction"].get<std::string>();
        if (j.contains("prefix") && j["prefix"].is_string())
            e.prefix = j["prefix"].get<std::string>();
        else if (j.contains("direction") && j["direction"].is_string())
            e.prefix = prefix_of(e.direction);
        if (j.contains("aliases") && j["aliases"].is_array()) {
            for (const auto& a : j["aliases"])
                if (a.is_string()) e.aliases.push_back(a.get<std::string>());
        }
    } catch (const std::exception& ex) {
        std::cerr << "[ct2.service] ignore bad sidecar " << meta.string() << ": " << ex.what() << std::endl;
    }
}

// Candidate compute types for the current backend. On CUDA the default is
// int8_float16 with a graceful fallback chain; on CPU int8 then float32.
std::vector<std::string> compute_candidates() {
    if (g_compute_type_requested != "auto") return {g_compute_type_requested};
    if (g_compute_resolved) return {g_compute_type};
    if (g_backend == "cuda") return {"int8_float16", "float16", "int8", "float32"};
    return {"int8", "float32"};
}

std::string create_translator_error(const std::string& what) {
    std::string s = "cannot create translator on " + g_device_label + ": " + what;
    return s;
}

std::shared_ptr<ModelEntry> load_model(const fs::path& dir, const std::string& id) {
    auto e = std::make_shared<ModelEntry>();
    e->id = id;
    e->dir = dir;
    e->direction = direction_of(id);
    e->prefix = prefix_of(e->direction);
    apply_sidecar(*e);

    const auto src = dir / "source.spm";
    const auto tgt = dir / "target.spm";
    e->source_spm = std::make_unique<sentencepiece::SentencePieceProcessor>();
    e->target_spm = std::make_unique<sentencepiece::SentencePieceProcessor>();
    auto st = e->source_spm->Load(src.string());
    if (!st.ok()) throw std::runtime_error("failed to load " + src.string() + ": " + st.ToString());
    st = e->target_spm->Load(tgt.string());
    if (!st.ok()) throw std::runtime_error("failed to load " + tgt.string() + ": " + st.ToString());

    const auto candidates = compute_candidates();
    std::string last_err;
    for (const auto& ct : candidates) {
        try {
            ctranslate2::models::ModelLoader loader(dir.string());
            loader.device = (g_backend == "cuda") ? ctranslate2::Device::CUDA : ctranslate2::Device::CPU;
            loader.device_indices = {g_backend == "cuda" ? g_gpu_index : 0};
            loader.compute_type = ctranslate2::str_to_compute_type(ct);
            loader.num_replicas_per_device = static_cast<size_t>(g_inter_threads);
            ctranslate2::ReplicaPoolConfig pool_config;
            pool_config.num_threads_per_replica = static_cast<size_t>(g_intra_threads);
            pool_config.max_queued_batches = 64;
            e->translator = std::make_unique<ctranslate2::Translator>(loader, pool_config);
            if (g_compute_type != ct) {
                if (g_compute_type_requested != "auto" || !g_compute_resolved)
                    std::cout << "[ct2.service] compute_type " << ct << " on " << g_device_label
                              << (g_compute_type_requested == "auto" && !g_compute_resolved &&
                                          !candidates.empty() && ct != candidates.front()
                                      ? " (fallback from " + candidates.front() + ")"
                                      : "")
                              << std::endl;
            }
            g_compute_type = ct;
            g_compute_resolved = true;
            last_err.clear();
            break;
        } catch (const std::exception& ex) {
            last_err = ct + ": " + ex.what();
            e->translator.reset();
        }
    }
    if (!e->translator) throw std::runtime_error(create_translator_error(last_err));
    return e;
}

void scan_models() {
    std::error_code ec;
    if (!fs::exists(g_models_root, ec) || !fs::is_directory(g_models_root, ec))
        throw std::runtime_error("models root does not exist: " + g_models_root.string());

    std::vector<fs::path> dirs;
    for (const auto& de : fs::directory_iterator(g_models_root, ec)) {
        if (!de.is_directory()) continue;
        if (!fs::exists(de.path() / "model.bin")) continue;
        dirs.push_back(de.path());
    }
    std::sort(dirs.begin(), dirs.end());

    for (const auto& dir : dirs) {
        const std::string id = dir.filename().string();
        try {
            const int64_t t0 = now_ms();
            auto e = load_model(dir, id);
            g_by_name[e->id] = e;
            if (!e->direction.empty()) g_by_name[e->direction] = e;
            for (const auto& a : e->aliases) g_by_name[a] = e;
            g_models.push_back(e);
            std::cout << "[ct2.service] loaded model " << e->id << " direction="
                      << (e->direction.empty() ? "(none)" : e->direction)
                      << " device=" << g_device_label << " compute_type=" << g_compute_type
                      << " inter_threads=" << g_inter_threads << " intra_threads=" << g_intra_threads
                      << " in " << (now_ms() - t0) << " ms" << std::endl;
        } catch (const std::exception& ex) {
            std::cerr << "[ct2.service] skip model " << id << ": " << ex.what() << std::endl;
        }
    }
    if (g_models.empty())
        throw std::runtime_error("no usable model found under " + g_models_root.string());
}

bool contains_cjk(const std::string& text) {
    const unsigned char* s = reinterpret_cast<const unsigned char*>(text.data());
    const size_t n = text.size();
    size_t i = 0;
    while (i < n) {
        uint32_t cp = 0;
        const unsigned char c = s[i];
        int len = 0;
        if (c < 0x80) { cp = c; len = 1; }
        else if ((c >> 5) == 0x6) { cp = c & 0x1F; len = 2; }
        else if ((c >> 4) == 0xE) { cp = c & 0x0F; len = 3; }
        else if ((c >> 3) == 0x1E) { cp = c & 0x07; len = 4; }
        else { i += 1; continue; }
        if (i + static_cast<size_t>(len) > n) break;
        for (int k = 1; k < len; ++k) cp = (cp << 6) | (s[i + k] & 0x3F);
        i += static_cast<size_t>(len);
        if ((cp >= 0x4E00 && cp <= 0x9FFF) || (cp >= 0x3400 && cp <= 0x4DBF) ||
            (cp >= 0xF900 && cp <= 0xFAFF) || (cp >= 0x20000 && cp <= 0x2FA1F))
            return true;
    }
    return false;
}

std::shared_ptr<ModelEntry> resolve_model(const std::string& requested, const std::string& text) {
    std::string name = requested;
    if (name.empty() || name == "auto") {
        name = contains_cjk(text) ? "zh-en" : "en-zh";
    }
    auto it = g_by_name.find(name);
    if (it == g_by_name.end()) throw ApiError("model_not_found", "unknown model: " + requested);
    return it->second;
}

ctranslate2::TranslationOptions build_options(const json& params) {
    ctranslate2::TranslationOptions o;
    o.beam_size = kDefaultBeamSize;
    o.repetition_penalty = kDefaultRepetitionPenalty;
    o.max_decoding_length = kDefaultMaxDecodingLength;

    if (!params.contains("options") || params["options"].is_null()) return o;
    const json& opt = params["options"];
    if (!opt.is_object()) throw ApiError("invalid_request", "options must be a JSON object");

    if (opt.contains("beam_size")) {
        if (!opt["beam_size"].is_number_integer())
            throw ApiError("invalid_request", "options.beam_size must be an integer");
        const int v = opt["beam_size"].get<int>();
        if (v < 1 || v > 10) throw ApiError("invalid_request", "options.beam_size must be in 1..10");
        o.beam_size = static_cast<size_t>(v);
    }
    if (opt.contains("max_decoding_length")) {
        if (!opt["max_decoding_length"].is_number_integer())
            throw ApiError("invalid_request", "options.max_decoding_length must be an integer");
        const int v = opt["max_decoding_length"].get<int>();
        if (v < 1 || v > 1024)
            throw ApiError("invalid_request", "options.max_decoding_length must be in 1..1024");
        o.max_decoding_length = static_cast<size_t>(v);
    }
    if (opt.contains("repetition_penalty")) {
        if (!opt["repetition_penalty"].is_number())
            throw ApiError("invalid_request", "options.repetition_penalty must be a number");
        const double v = opt["repetition_penalty"].get<double>();
        if (v < 0.5 || v > 5.0)
            throw ApiError("invalid_request", "options.repetition_penalty must be in 0.5..5.0");
        o.repetition_penalty = static_cast<float>(v);
    }
    return o;
}

std::string require_text(const json& params) {
    if (!params.contains("text") || !params["text"].is_string())
        throw ApiError("invalid_request", "missing string field: text");
    return params["text"].get<std::string>();
}

std::string requested_model(const json& params) {
    if (!params.contains("model") || params["model"].is_null()) return "auto";
    if (!params["model"].is_string()) throw ApiError("invalid_request", "model must be a string");
    return params["model"].get<std::string>();
}

bool blank_text(const std::string& s) {
    for (unsigned char c : s)
        if (!(c == ' ' || c == '\t' || c == '\r' || c == '\n')) return false;
    return true;
}

// ---------------------------------------------------------------- handlers
json do_translate_one(const std::string& text, const std::string& model_req, const json& params,
                      double* elapsed_out) {
    const int64_t t0 = now_ms();
    auto entry = resolve_model(model_req, text);
    const auto options = build_options(params);

    json result;
    result["model"] = entry->id;
    result["direction"] = entry->direction;

    if (blank_text(text)) {
        result["text"] = text;
        result["source_tokens"] = 0;
        result["target_tokens"] = 0;
        result["elapsed_ms"] = 0.0;
        if (elapsed_out) *elapsed_out = 0.0;
        return result;
    }

    std::vector<std::string> pieces = entry->source_spm->EncodeAsPieces(text);
    if (!entry->prefix.empty()) pieces.insert(pieces.begin(), entry->prefix);

    std::vector<std::vector<std::string>> batch;
    batch.push_back(std::move(pieces));
    const auto results = entry->translator->translate_batch(batch, options);
    if (results.empty() || results[0].hypotheses.empty())
        throw ApiError("internal", "translator returned no hypothesis");
    const auto& target_tokens = results[0].hypotheses[0];
    const std::string translated = entry->target_spm->DecodePieces(target_tokens);

    const double spent = static_cast<double>(now_ms() - t0);
    result["text"] = translated;
    result["source_tokens"] = batch[0].size();
    result["target_tokens"] = target_tokens.size();
    result["elapsed_ms"] = spent;
    if (elapsed_out) *elapsed_out = spent;
    return result;
}

json handle_translate(const request& r) {
    const std::string text = require_text(r.params);
    const std::string model = requested_model(r.params);
    return do_translate_one(text, model, r.params, nullptr);
}

json handle_translate_batch(const request& r) {
    if (!r.params.contains("texts") || !r.params["texts"].is_array())
        throw ApiError("invalid_request", "missing array field: texts");
    const json& texts = r.params["texts"];
    if (texts.size() > kMaxBatchTexts)
        throw ApiError("invalid_request", "texts exceeds the limit of " + std::to_string(kMaxBatchTexts));
    const std::string model = requested_model(r.params);
    json results = json::array();
    for (const auto& item : texts) {
        if (!item.is_string()) throw ApiError("invalid_request", "texts must contain only strings");
        results.push_back(do_translate_one(item.get<std::string>(), model, r.params, nullptr));
    }
    json data;
    data["results"] = std::move(results);
    return data;
}

json handle_list_models() {
    json arr = json::array();
    for (const auto& e : g_models) {
        json aliases = json::array();
        if (!e->direction.empty()) aliases.push_back(e->direction);
        for (const auto& a : e->aliases) aliases.push_back(a);
        json m;
        m["id"] = e->id;
        m["aliases"] = aliases;
        m["direction"] = e->direction;
        m["prefix"] = e->prefix;
        m["loaded"] = (e->translator != nullptr);
        m["compute_type"] = g_compute_type;
        m["device"] = g_device_label;
        m["path"] = e->dir.string();
        arr.push_back(m);
    }
    json data;
    data["models"] = arr;
    data["default"] = "auto";
    return data;
}

json handle_info() {
    json data;
    data["service"] = "CT2-LF";
    data["version"] = kServiceVersion;
    data["ct2"] = ct2_revision_label();
    data["protocol"] = kProtocolVersion;
    data["backend"] = g_backend;                       // selected compute backend: "cpu" | "cuda"
    data["backend_variant"] = kBackendVariant;         // build variant: "cpu" | "gpu"
    data["backend_requested"] = g_backend_requested;   // "auto" | "cpu" | "gpu"
    data["backend_note"] = g_backend_note;
    data["device"] = g_device_label;                   // "cpu" | "cuda:<index>"
    data["device_index"] = (g_backend == "cuda") ? g_gpu_index : 0;
    data["cuda_device_count"] = g_cuda_device_count;
    json avail = json::array();
    avail.push_back("cpu");
    if (g_cuda_available) avail.push_back("cuda");
    data["available_backends"] = avail;
    data["compute_type"] = g_compute_type;
    data["compute_type_requested"] = g_compute_type_requested;
    data["max_concurrent"] = g_inter_threads;
    data["intra_threads"] = g_intra_threads;
    data["inter_threads"] = g_inter_threads;
    data["models_loaded"] = g_models.size();
    data["models_ready"] = g_models_ready;             // report only; never triggers a download
    data["auto_fetch"] = g_auto_fetch;
    data["auto_fetch_note"] = g_auto_fetch_note;
    data["model_source"] = g_model_source;
    data["models_root"] = g_models_root.string();
    data["endpoint"] = g_endpoint;
    data["app"] = g_app_name;
    data["uptime_s"] = (now_ms() - g_start_ms) / 1000.0;
    data["requests"] = g_request_count.load();
    data["errors"] = g_error_count.load();
    return data;
}

json handle_tokenize(const request& r) {
    const std::string text = require_text(r.params);
    const std::string model = requested_model(r.params);
    auto entry = resolve_model(model, text);
    std::vector<std::string> pieces = entry->source_spm->EncodeAsPieces(text);
    json tokens = json::array();
    for (const auto& p : pieces) tokens.push_back(p);
    json data;
    data["model"] = entry->id;
    data["direction"] = entry->direction;
    data["prefix"] = entry->prefix;
    data["tokens"] = tokens;
    return data;
}

// ---------------------------------------------------------------- callbacks
// All callbacks run on LingoFuse TCompute worker threads. They never call back
// into LingoFuse; every exception is converted into an error envelope because
// LingoFuse swallows exceptions escaping a callback.
template <typename Fn>
void guarded(const char* api, void* input, void* output, Fn fn) {
    const int64_t t0 = now_ms();
    try {
        request r = parse_request(read_call(input));
        if (r.bad) {
            ++g_error_count;
            write_call(output, error_envelope(api, "invalid_request", r.bad_message, double(now_ms() - t0)));
            return;
        }
        const json data = fn(r);
        ++g_request_count;
        // fn returns {"__elapsed__": ...} when it wants meta to carry the work time.
        write_call(output, ok_envelope(api, data, double(now_ms() - t0)));
    } catch (const ApiError& e) {
        ++g_error_count;
        g_last_error = e.what();
        std::cerr << "[ct2.service] " << api << " -> " << e.code << ": " << e.what() << std::endl;
        write_call(output, error_envelope(api, e.code, e.what(), double(now_ms() - t0)));
    } catch (const std::exception& e) {
        ++g_error_count;
        g_last_error = e.what();
        std::cerr << "[ct2.service] " << api << " failed: " << e.what() << std::endl;
        write_call(output, error_envelope(api, "internal", e.what(), double(now_ms() - t0)));
    } catch (...) {
        ++g_error_count;
        write_call(output, error_envelope(api, "internal", "unknown error", double(now_ms() - t0)));
    }
}

void LF_CDECL on_translate(void*, void* input, void* output) {
    guarded("translate", input, output, [](const request& r) { return handle_translate(r); });
}
void LF_CDECL on_translate_batch(void*, void* input, void* output) {
    guarded("translate_batch", input, output, [](const request& r) { return handle_translate_batch(r); });
}
void LF_CDECL on_list_models(void*, void* input, void* output) {
    guarded("list_models", input, output, [](const request&) { return handle_list_models(); });
}
void LF_CDECL on_info(void*, void* input, void* output) {
    guarded("info", input, output, [](const request&) { return handle_info(); });
}
void LF_CDECL on_tokenize(void*, void* input, void* output) {
    guarded("tokenize", input, output, [](const request& r) { return handle_tokenize(r); });
}
void LF_CDECL on_shutdown(void*, void*, void* output) {
    const int64_t t0 = now_ms();
    write_call(output, ok_envelope("shutdown", json{{"stopping", true}}, double(now_ms() - t0)));
    g_running.store(false);
}

// ---------------------------------------------------------------- args
struct options {
    std::string endpoint = kDefaultEndpoint;
    std::string app = kServiceName;
    fs::path models;
    std::string backend;  // empty -> CT2LF_BACKEND env -> "auto"
    int gpu_index = 0;
    std::string compute_type = "auto";
    int inter_threads = 2;
    int intra_threads = 4;
    int auto_fetch_cli = -1;  // -1 = env/default, 0 = --no-auto-download, 1 = --auto-download
    std::string model_source; // empty -> CT2LF_MODEL_SOURCE -> "modelscope"
};

void print_usage() {
    std::cout
        << "usage: ct2_lf_service.exe [options]\n"
        << "  --backend <auto|cpu|gpu>  compute backend to use (default auto; env CT2LF_BACKEND)\n"
        << "      auto  prefer GPU when the CUDA build sees a device, otherwise CPU\n"
        << "      cpu   force CPU/Ruy backend (available in both build variants)\n"
        << "      gpu   require CUDA; exits with code 7 when no CUDA device is usable\n"
        << "  --gpu-index <n>           CUDA device index for the gpu backend (default 0)\n"
        << "  --endpoint <addr>         LingoFuse endpoint (default ipc:ct2)\n"
        << "  --app <name>              LingoFuse app name (default CT2)\n"
        << "  --models <dir>            models root (default: CT2LF_MODELS, <exe>\\models,\n"
        << "                            <exe>\\..\\models, then local_resources\\models)\n"
        << "  --auto-download           fetch missing OPUS-MT models on startup via\n"
        << "                            scripts/download_models.py (default: enabled)\n"
        << "  --no-auto-download        disable startup model download (env CT2LF_AUTO_FETCH=0)\n"
        << "  --model-source <name>     modelscope (default) or hf; env CT2LF_MODEL_SOURCE\n"
        << "  --compute-type <type>     auto (default: int8 on cpu, int8_float16 with\n"
        << "                            float16/int8/float32 fallback on cuda) or an explicit\n"
        << "                            CTranslate2 compute type (int8, int8_float32, float32...)\n"
        << "  --inter-threads <n>       parallel translator replicas per model (default 2)\n"
        << "  --intra-threads <n>       compute threads per replica (default 4)\n"
        << "  --help\n"
        << "exit codes: 0 ok, 1 bad args, 2 model init, 3 LingoFuse runtime, 4 app,\n"
        << "            5 register, 6 prepare, 7 backend unavailable\n";
}

fs::path exe_dir() {
#ifdef _WIN32
    char buf[MAX_PATH] = {0};
    const DWORD n = GetModuleFileNameA(nullptr, buf, MAX_PATH);
    if (n > 0 && n < MAX_PATH) return fs::path(std::string(buf, n)).parent_path();
#endif
    return fs::current_path();
}

bool parse_args(int argc, char** argv, options& o) {
    for (int i = 1; i < argc; ++i) {
        const std::string a = argv[i];
        auto need = [&](const char* name) -> std::string {
            if (i + 1 >= argc) throw std::runtime_error(std::string("missing value for ") + name);
            return argv[++i];
        };
        if (a == "--help" || a == "-h") { print_usage(); return false; }
        else if (a == "--endpoint") o.endpoint = need("--endpoint");
        else if (a == "--app") o.app = need("--app");
        else if (a == "--models") o.models = fs::path(need("--models"));
        else if (a == "--backend" || a == "--device") o.backend = need("--backend");
        else if (a == "--gpu-index") o.gpu_index = std::stoi(need("--gpu-index"));
        else if (a == "--compute-type") o.compute_type = need("--compute-type");
        else if (a == "--inter-threads") o.inter_threads = std::stoi(need("--inter-threads"));
        else if (a == "--intra-threads") o.intra_threads = std::stoi(need("--intra-threads"));
        else if (a == "--auto-download") o.auto_fetch_cli = 1;
        else if (a == "--no-auto-download") o.auto_fetch_cli = 0;
        else if (a == "--model-source") o.model_source = lower_ascii(need("--model-source"));
        else throw std::runtime_error("unknown option: " + a);
    }
    if (o.inter_threads < 1 || o.inter_threads > 16) throw std::runtime_error("--inter-threads must be 1..16");
    if (o.intra_threads < 1 || o.intra_threads > 64) throw std::runtime_error("--intra-threads must be 1..64");
    if (o.gpu_index < 0) throw std::runtime_error("--gpu-index must be >= 0");
    if (!o.model_source.empty() && o.model_source != "modelscope" && o.model_source != "hf")
        throw std::runtime_error("--model-source must be modelscope or hf");
    o.compute_type = lower_ascii(o.compute_type);
    return true;
}

fs::path resolve_models_root(const fs::path& requested) {
    std::error_code ec;
    if (!requested.empty()) return requested;
    if (const char* env = std::getenv("CT2LF_MODELS")) {
        if (*env) return fs::path(env);
    }
    const fs::path beside = exe_dir() / "models";
    if (fs::exists(beside, ec) && fs::is_directory(beside, ec)) return beside;
    // deploy/{cpu,gpu}/ct2_lf_service.exe -> deploy/models (shared between variants)
    const fs::path parent_models = exe_dir().parent_path() / "models";
    if (fs::exists(parent_models, ec) && fs::is_directory(parent_models, ec)) return parent_models;
    return fs::path("D:\\git\\CTranslate2\\local_resources\\models");
}

bool is_nonempty_file(const fs::path& p) {
    std::error_code ec;
    return fs::is_regular_file(p, ec) && fs::file_size(p, ec) > 0;
}

// The two default OPUS-MT models and the eight files download_models.py fetches.
bool default_model_complete(const char* subdir) {
    static const char* kFiles[] = {
        "model.bin", "config.json", "generation_config.json", "shared_vocabulary.json",
        "source.spm", "target.spm", "tokenizer_config.json", "vocab.json"};
    const fs::path dir = g_models_root / subdir;
    for (const char* f : kFiles)
        if (!is_nonempty_file(dir / f)) return false;
    return true;
}

bool default_models_complete() {
    return default_model_complete("opus-mt-en-zh") && default_model_complete("opus-mt-zh-en");
}

bool has_custom_model_dir() {
    std::error_code ec;
    if (!fs::exists(g_models_root, ec) || !fs::is_directory(g_models_root, ec)) return false;
    for (const auto& de : fs::directory_iterator(g_models_root, ec)) {
        if (!de.is_directory()) continue;
        const std::string name = de.path().filename().string();
        if (name == "opus-mt-en-zh" || name == "opus-mt-zh-en") continue;
        if (is_nonempty_file(de.path() / "model.bin")) return true;
    }
    return false;
}

fs::path find_downloader_script() {
    std::error_code ec;
    std::vector<fs::path> candidates;
    if (const char* env = std::getenv("CT2LF_DOWNLOAD_SCRIPT")) {
        if (*env) candidates.emplace_back(env);
    }
    const fs::path here = exe_dir();
    candidates.push_back(here / "download_models.py");
    candidates.push_back(here.parent_path() / "download_models.py");
    candidates.push_back(here.parent_path() / "scripts" / "download_models.py");
    candidates.push_back(here.parent_path().parent_path() / "download_models.py");
    candidates.push_back(here.parent_path().parent_path() / "scripts" / "download_models.py");
    candidates.push_back(here.parent_path().parent_path().parent_path() / "scripts" / "download_models.py");
    candidates.push_back(fs::current_path() / "download_models.py");
    candidates.push_back(fs::current_path() / "scripts" / "download_models.py");
    for (const auto& c : candidates)
        if (fs::is_regular_file(c, ec)) return c;
    return {};
}

#ifdef _WIN32
std::string search_exe_on_path(const char* name) {
    char buf[MAX_PATH * 4] = {0};
    const DWORD n = SearchPathA(nullptr, name, nullptr, sizeof(buf), buf, nullptr);
    if (n > 0 && n < sizeof(buf)) return std::string(buf, n);
    return {};
}

bool find_python(std::string& exe, std::string& prefix_args) {
    if (const char* env = std::getenv("CT2LF_PYTHON")) {
        if (*env && is_nonempty_file(fs::path(env))) { exe = env; prefix_args.clear(); return true; }
    }
    if (const char* env = std::getenv("CT2LF_PYTHON")) {
        if (*env) { exe = env; prefix_args.clear(); return true; }  // let CreateProcess resolve it
    }
    std::string p = search_exe_on_path("python.exe");
    if (!p.empty()) { exe = p; prefix_args.clear(); return true; }
    p = search_exe_on_path("python3.exe");
    if (!p.empty()) { exe = p; prefix_args.clear(); return true; }
    p = search_exe_on_path("py.exe");
    if (!p.empty()) { exe = p; prefix_args = "-3 "; return true; }
    return false;
}

// First-start model fill: run the bundled scripts/download_models.py synchronously
// before the LingoFuse endpoint becomes visible.  Never called from info/health.
bool run_auto_fetch() {
    if (default_models_complete()) return true;
    std::error_code ec;
    const bool default_dir_present = fs::exists(g_models_root / "opus-mt-en-zh", ec) ||
                                     fs::exists(g_models_root / "opus-mt-zh-en", ec);
    if (has_custom_model_dir() && !default_dir_present) {
        std::cout << "[ct2.service] auto-fetch skipped: custom model directory found under "
                  << g_models_root.string() << std::endl;
        return true;
    }
    const fs::path script = find_downloader_script();
    if (script.empty()) {
        std::cerr << "[ct2.service] auto-fetch skipped: download_models.py not found near "
                  << exe_dir().string() << " (put scripts/download_models.py in the repo root "
                  << "or point CT2LF_DOWNLOAD_SCRIPT at it)\n";
        return false;
    }
    std::string py, py_prefix;
    if (!find_python(py, py_prefix)) {
        std::cerr << "[ct2.service] auto-fetch skipped: Python 3 not found in PATH "
                  << "(set CT2LF_PYTHON or run download_models.py manually)\n";
        return false;
    }
    fs::create_directories(g_models_root, ec);
    auto quote = [](const std::string& s) { return "\"" + s + "\""; };
    const std::string cmd = quote(py) + " " + py_prefix + quote(script.string()) +
                            " --source " + g_model_source + " --dest " +
                            quote(g_models_root.string()) + " --target service";
    std::cout << "[ct2.service] auto-fetch: models missing or incomplete under "
              << g_models_root.string() << "; running " << script.string()
              << " --source " << g_model_source << std::endl;
    STARTUPINFOA si{};
    si.cb = sizeof(si);
    si.dwFlags = STARTF_USESHOWWINDOW;
    si.wShowWindow = SW_HIDE;
    PROCESS_INFORMATION pi{};
    std::vector<char> mutable_cmd(cmd.begin(), cmd.end());
    mutable_cmd.push_back('\0');
    const BOOL ok = CreateProcessA(nullptr, mutable_cmd.data(), nullptr, nullptr, TRUE,
                                   CREATE_NO_WINDOW, nullptr, nullptr, &si, &pi);
    if (!ok) {
        std::cerr << "[ct2.service] auto-fetch failed to start downloader (error "
                  << static_cast<unsigned long>(GetLastError()) << ")\n";
        return false;
    }
    WaitForSingleObject(pi.hProcess, INFINITE);
    DWORD exit_code = 1;
    GetExitCodeProcess(pi.hProcess, &exit_code);
    CloseHandle(pi.hThread);
    CloseHandle(pi.hProcess);
    const bool done = (exit_code == 0) && default_models_complete();
    std::cout << "[ct2.service] auto-fetch finished: exit=" << exit_code
              << " models_complete=" << (done ? "true" : "false") << std::endl;
    return done;
}
#endif

void drain_status() {
    while (LF_GetStatusCount() > 0) {
        const char* s = LF_GetStatus();
        if (!s) break;
        std::cout << "[LF] " << s << std::endl;
    }
}

}  // namespace

int main(int argc, char** argv) {
#ifdef _WIN32
    SetConsoleOutputCP(CP_UTF8);
#endif
    options o;
    try {
        if (!parse_args(argc, argv, o)) return 0;
    } catch (const std::exception& e) {
        std::cerr << "[ct2.service] " << e.what() << "\n";
        print_usage();
        return 1;
    }
    g_endpoint = o.endpoint;
    g_app_name = o.app;
    g_compute_type_requested = o.compute_type.empty() ? "auto" : lower_ascii(o.compute_type);
    g_compute_type = g_compute_type_requested;
    g_inter_threads = o.inter_threads;
    g_intra_threads = o.intra_threads;
    g_gpu_index = o.gpu_index;
    g_models_root = fs::absolute(resolve_models_root(o.models));
    g_start_ms = now_ms();

    g_model_source = "modelscope";
    if (const char* env = std::getenv("CT2LF_MODEL_SOURCE")) {
        if (*env) g_model_source = lower_ascii(env);
    }
    if (!o.model_source.empty()) g_model_source = o.model_source;
    if (g_model_source != "modelscope" && g_model_source != "hf") {
        std::cerr << "[ct2.service] invalid model source: " << g_model_source
                  << " (expected modelscope or hf)\n";
        return 1;
    }
    bool auto_fetch = true;
    std::string auto_note = "enabled (default)";
    if (const char* env = std::getenv("CT2LF_AUTO_FETCH")) {
        if (*env) {
            const std::string v = lower_ascii(env);
            if (v == "0" || v == "false" || v == "off" || v == "no") {
                auto_fetch = false;
                auto_note = "disabled by CT2LF_AUTO_FETCH=" + v;
            } else {
                auto_note = "enabled by CT2LF_AUTO_FETCH=" + v;
            }
        }
    }
    if (o.auto_fetch_cli == 0) { auto_fetch = false; auto_note = "disabled by --no-auto-download"; }
    if (o.auto_fetch_cli == 1) { auto_fetch = true; auto_note = "enabled by --auto-download"; }
    g_auto_fetch = auto_fetch;
    g_auto_fetch_note = auto_note;

    std::string backend_req = o.backend;
    if (backend_req.empty()) {
        if (const char* env = std::getenv("CT2LF_BACKEND")) {
            if (*env) backend_req = env;
        }
    }
    if (backend_req.empty()) backend_req = "auto";
    g_backend_requested = lower_ascii(backend_req);
    std::string backend_err;
    if (!select_backend(g_backend_requested, backend_err)) {
        std::cerr << "[ct2.service] backend init failed: " << backend_err << "\n";
        return 7;
    }

    std::cout << "[ct2.service] CT2-LF " << kServiceVersion << " ct2=" << ct2_revision_label()
              << " variant=" << kBackendVariant << " backend=" << g_backend_requested << " -> "
              << g_device_label << "[" << g_backend_note << "] compute_type="
              << (g_compute_type == "auto" ? std::string("auto") : g_compute_type) << std::endl;
    std::cout << "[ct2.service] models root: " << g_models_root.string() << std::endl;

    // 0. Optional first-start auto-fetch of the default OPUS-MT models.  info does
    //    not trigger downloads; this runs once before the models are scanned.
    if (!g_auto_fetch) {
        std::cout << "[ct2.service] auto-fetch disabled (" << g_auto_fetch_note << ")" << std::endl;
    } else {
#ifdef _WIN32
        if (!default_models_complete()) run_auto_fetch();
#endif
    }

    // 1. Load every model before the endpoint becomes visible to clients.
    try {
        scan_models();
        g_models_ready = !g_models.empty();
    } catch (const std::exception& e) {
        std::cerr << "[ct2.service] model init failed: " << e.what() << "\n";
        if (!g_auto_fetch)
            std::cerr << "[ct2.service] hint: start models were not found and auto-fetch is disabled; "
                         "run download_models.py or drop the model folders under " << g_models_root.string() << "\n";
        return 2;
    }

    // 2. LingoFuse runtime: load DLL first, then the documented prepare order.
    if (!LF_LoadLibrary()) {
        std::cerr << "[ct2.service] LF_LoadLibrary failed: LingoFuse64.dll not found (exe dir or PATH)\n";
        return 3;
    }
    LF_SetOption("Quiet", "True");
    LF_ResetPrepare();
    const int svc_rc = LF_PrepareService(g_endpoint.c_str(), g_endpoint.c_str());
    if (svc_rc != 1) {
        std::cerr << "[ct2.service] LF_PrepareService(" << g_endpoint << ") failed: rc=" << svc_rc << "\n";
        LF_FreeLibrary();
        return 3;
    }
    TAppHnd app = LF_CreateApp(g_app_name.c_str(), kServiceDesc);
    if (!app) {
        std::cerr << "[ct2.service] LF_CreateApp failed\n";
        LF_FreeLibrary();
        return 4;
    }
    const int cli_rc = LF_PrepareClient(g_endpoint.c_str(), app);
    if (cli_rc < 0) {
        std::cerr << "[ct2.service] LF_PrepareClient(" << g_endpoint << ") failed: rc=" << cli_rc << "\n";
        LF_FreeApp(app);
        LF_FreeLibrary();
        return 3;
    }

    struct api {
        const char* name;
        const char* desc;
        LF_CallFunc fn;
    };
    const api apis[] = {
        {"translate", "translate one UTF-8 text (raw text in, raw text out)", on_translate},
        {"translate_batch", "translate a JSON array of UTF-8 texts", on_translate_batch},
        {"list_models", "list registered models and load state", on_list_models},
        {"info", "service version, device, thread budget and stats", on_info},
        {"tokenize", "split text into SentencePiece tokens", on_tokenize},
        {"shutdown", "stop the service", on_shutdown},
    };
    for (const auto& a : apis) {
        if (!LF_RegisterCall(app, a.name, a.desc, nullptr, a.fn)) {
            std::cerr << "[ct2.service] register " << a.name << " failed\n";
            LF_FreeApp(app);
            LF_FreeLibrary();
            return 5;
        }
        std::cout << "[ct2.service] exposed " << a.name << std::endl;
    }

    const int done = LF_PrepareDone();
    if (done != 1) {
        std::cerr << "[ct2.service] LF_PrepareDone failed: rc=" << done << "\n";
        LF_ExitMainThread();
        LF_Shutdown();
        LF_FreeApp(app);
        LF_FreeLibrary();
        return 6;
    }

    std::signal(SIGINT, [](int) { g_running.store(false); });
    std::signal(SIGTERM, [](int) { g_running.store(false); });
    std::thread([] {
        std::string line;
        while (std::getline(std::cin, line)) {
            if (line == "quit" || line == "exit") {
                g_running.store(false);
                break;
            }
            if (line == "info") {
                std::cout << handle_info().dump() << std::endl;
            } else if (line == "status") {
                drain_status();
            }
        }
    }).detach();

    std::cout << "[ct2.service] ready: endpoint=" << g_endpoint << " app=" << g_app_name
              << " backend=" << g_backend << " device=" << g_device_label
              << " compute_type=" << g_compute_type << " models=" << g_models.size()
              << " auto_fetch=" << (g_auto_fetch ? "on" : "off")
              << " source=" << g_model_source << std::endl;

    while (g_running.load()) {
        drain_status();
        std::this_thread::sleep_for(std::chrono::milliseconds(50));
    }

    std::cout << "[ct2.service] shutting down" << std::endl;
    for (const auto& a : apis)
        LF_Unregister(app, a.name);
    LF_ExitMainThread();
    LF_Shutdown();
    LF_FreeApp(app);
    LF_FreeLibrary();
    {
        std::lock_guard<std::mutex> lock(g_model_mu);
        g_models.clear();
        g_by_name.clear();
    }
    std::cout << "[ct2.service] stopped" << std::endl;
    return 0;
}