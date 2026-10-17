// Build as an example in the official ion-schema-rust checkout (see README).
// This is test scaffolding, not part of either Ada library or command.
use ion_rs::Element;
use ion_schema::{system::SchemaSystem, AsDocumentHint};
use std::{env, fs, process};

fn main() {
    let args: Vec<String> = env::args().collect();
    assert_eq!(args.len(), 4, "schema_oracle CONTRACT TYPE DATA");
    let contract = Element::read_one(fs::read(&args[1]).unwrap()).unwrap();
    let definitions = contract.as_struct().unwrap().get("schemas").unwrap();
    let schema_text = definitions
        .as_sequence().unwrap().elements()
        .map(|value| value.to_string()).collect::<Vec<_>>().join("\n");
    let mut system = SchemaSystem::new(vec![]);
    let schema = system.new_schema(schema_text.as_bytes(), "command-contract").unwrap();
    let schema_type = schema.get_type(&args[2]).unwrap();
    let values = Element::read_all(fs::read(&args[3]).unwrap()).unwrap();
    if let Err(violation) = schema_type.validate(values.as_document()) {
        eprintln!("{violation:#?}");
        process::exit(1);
    }
}
