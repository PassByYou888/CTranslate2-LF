/* ct2lf_api.h - CT2-LF translation service API declaration (v1).
 *
 * Single source of truth for the LingoFuse code generators
 * (code_decl_to_abi / code_decl_to_json_abi / code_decl_to_mcp).  The native
 * service registers the same operations under the short API names
 * (translate, translate_batch, list_models, info, tokenize, shutdown).
 */
#ifndef CT2LF_API_H
#define CT2LF_API_H

/**
 * Translate one UTF-8 text with the local CT2 translation service.
 * @param text source text in UTF-8 (raw text, not tokenized)
 * @param model model id or alias such as "opus-mt-en-zh" or "zh-en"; "auto" detects the direction
 * @param options_json JSON object with optional beam_size, max_decoding_length, repetition_penalty; pass "{}" for defaults
 * @return JSON result string {"ok":true,"data":{"text":"..."}}; release it with ct2lf_free_string
 */
const char * ct2lf_translate(const char * text, const char * model, const char * options_json);

/**
 * Translate a JSON array of UTF-8 texts and keep the input order.
 * @param texts_json JSON array of strings, for example ["hello","world"]
 * @param model model id, alias, or "auto"
 * @param options_json JSON object with optional decoding options; pass "{}" for defaults
 * @return JSON result string {"ok":true,"data":{"results":[...]}}; release it with ct2lf_free_string
 */
const char * ct2lf_translate_batch(const char * texts_json, const char * model, const char * options_json);

/**
 * List the models registered in the service and whether they are loaded.
 * @return JSON result string {"ok":true,"data":{"models":[...]}}; release it with ct2lf_free_string
 */
const char * ct2lf_list_models(void);

/**
 * Return service version, device, backend, thread budget and uptime.
 * @return JSON result string {"ok":true,"data":{"service":"CT2-LF",...}}; release it with ct2lf_free_string
 */
const char * ct2lf_info(void);

/**
 * Split a UTF-8 text into SentencePiece tokens using the model tokenizer.
 * @param text source text in UTF-8
 * @param model model id, alias, or "auto"
 * @return JSON result string {"ok":true,"data":{"tokens":[...]}}; release it with ct2lf_free_string
 */
const char * ct2lf_tokenize(const char * text, const char * model);

/**
 * Release a string returned by any other ct2lf_ function.
 * @param text pointer returned by ct2lf_translate, ct2lf_translate_batch, ct2lf_list_models, ct2lf_info or ct2lf_tokenize
 */
void ct2lf_free_string(const char * text);

#endif /* CT2LF_API_H */